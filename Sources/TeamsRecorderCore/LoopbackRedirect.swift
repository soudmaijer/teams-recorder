import Foundation
import Network

/// Reads the redirect of a browser sign-in from the HTTP request the browser sends to `http://localhost:<port>`.
public enum LoopbackRedirect {
    /// The authorization code in a request head such as `GET /?code=…&state=… HTTP/1.1`.
    /// Nil for anything that is not our redirect: a wrong or missing `state`, a favicon, a browser
    /// preconnect, or a stray local request. The caller answers 404 and keeps waiting, so one hostile
    /// or stray request cannot fail a good sign-in. Only a request carrying our own `state` is acted on.
    /// Throws the error Microsoft sent, or `missing_code`.
    public static func code(fromRequest head: String, expectedState: String, host: String? = nil) throws -> String? {
        let requestLine = head.split(whereSeparator: \.isNewline).first ?? ""
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2, parts[0] == "GET" else { return nil }
        let target = String(parts[1])
        let path = target.split(separator: "?", maxSplits: 1).first.map(String.init) ?? target
        guard path == "/" || path.isEmpty else { return nil }
        // Block DNS rebinding: a redirect the browser made always has a loopback Host.
        if let host, !host.isEmpty, !isLoopbackHost(host) { return nil }
        let query = target.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
        let value = queryValues(query)
        // Not our redirect unless it carries our state: ignore everything else.
        guard value("state") == expectedState else { return nil }
        if let error = value("error") {
            throw GraphError(code: error, description: value("error_description") ?? "")
        }
        guard let code = value("code"), !code.isEmpty else {
            throw GraphError(code: "missing_code", description: "")
        }
        return code
    }

    /// Parses `a=1&b=2` into a lookup, percent-decoding each value and turning `+` into a space.
    /// Defensive: a raw unencoded character that would make URLComponents return nil is tolerated.
    private static func queryValues(_ query: String) -> (String) -> String? {
        var map: [String: String] = [:]
        for pair in query.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            guard let name = kv.first.map(String.init) else { continue }
            let raw = kv.count > 1 ? String(kv[1]) : ""
            let decoded = raw.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? raw
            if map[name] == nil { map[name] = decoded }
        }
        return { map[$0] }
    }

    private static func isLoopbackHost(_ host: String) -> Bool {
        // Host is "name", "name:port", "[ipv6]" or "[ipv6]:port". Take the name without the port.
        let name: String
        if host.hasPrefix("["), let end = host.firstIndex(of: "]") {
            name = String(host[host.index(after: host.startIndex)..<end])
        } else {
            name = host.split(separator: ":").first.map(String.init) ?? host
        }
        return name == "localhost" || name == "127.0.0.1" || name == "::1"
    }

    /// The page the browser shows after the redirect.
    public static func response(succeeded: Bool) -> Data {
        let title = succeeded ? String(localized: "Klaar, je kunt dit tabblad sluiten.") : String(localized: "Aanmelden is niet gelukt. Bekijk de melding in Teams Recorder.")
        let body = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><title>Teams Recorder</title></head>"
            + "<body style=\"font-family:-apple-system,sans-serif;margin:4em;text-align:center\"><h2>\(title)</h2></body></html>"
        return httpResponse(status: "200 OK", body: body)
    }

    static let notFound = httpResponse(status: "404 Not Found", body: "")

    private static func httpResponse(status: String, body: String) -> Data {
        let bytes = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(bytes.count)\r\nConnection: close\r\n\r\n"
        return Data(head.utf8) + bytes
    }
}

/// A one-shot HTTP listener on the loopback interface (IPv4 and IPv6) that waits for the sign-in redirect.
public final class LoopbackRedirectServer: @unchecked Sendable {
    private let expectedState: String
    private let listener: NWListener
    private let queue = DispatchQueue(label: "nl.sourcelabs.teamsrecorder.loopback")
    // Only touched on `queue`.
    private var ready: CheckedContinuation<UInt16, Error>?
    private var waiter: CheckedContinuation<String, Error>?
    private var result: Result<String, Error>?

    public init(expectedState: String) throws {
        self.expectedState = expectedState
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
    }

    /// Starts listening on a free port and returns it.
    public func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                ready = continuation
                listener.stateUpdateHandler = { [weak self] state in self?.listenerChanged(state) }
                listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
                listener.start(queue: queue)
            }
        }
    }

    /// Waits for the redirect. Throws `timeout` after `timeout` seconds, `cancelled` after `cancel()`.
    public func code(timeout: TimeInterval = 300) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                if let result { return continuation.resume(with: result) }
                waiter = continuation
                queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                    self?.finish(.failure(GraphError(code: "timeout", description: "")))
                }
            }
        }
    }

    public func cancel() {
        queue.async { [self] in finish(.failure(GraphError(code: "cancelled", description: ""))) }
    }

    private func listenerChanged(_ state: NWListener.State) {
        switch state {
        case .ready:
            ready?.resume(returning: listener.port?.rawValue ?? 0)
            ready = nil
        case .failed(let error):
            ready?.resume(throwing: error)
            ready = nil
            finish(.failure(error))
        case .cancelled:
            ready?.resume(throwing: GraphError(code: "cancelled", description: ""))
            ready = nil
        default:
            break
        }
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    /// Reads until the end of the request head, at most 16 KB.
    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self else { return connection.cancel() }
            let buffer = buffer + (data ?? Data())
            let head = String(decoding: buffer, as: UTF8.self)
            if head.contains("\r\n\r\n") || isComplete || error != nil || buffer.count >= 16_384 {
                handle(head: head, on: connection)
            } else {
                receive(on: connection, buffer: buffer)
            }
        }
    }

    private func handle(head: String, on connection: NWConnection) {
        let host = head.split(whereSeparator: \.isNewline)
            .first { $0.lowercased().hasPrefix("host:") }
            .map { $0.dropFirst("host:".count).trimmingCharacters(in: .whitespaces) }
        let outcome: Result<String, Error>?
        do {
            outcome = try LoopbackRedirect.code(fromRequest: head, expectedState: expectedState, host: host).map { .success($0) }
        } catch {
            outcome = .failure(error)
        }
        let reply: Data
        if let outcome, result == nil {
            reply = LoopbackRedirect.response(succeeded: (try? outcome.get()) != nil)
        } else {
            reply = LoopbackRedirect.notFound
        }
        connection.send(content: reply, completion: .contentProcessed { _ in connection.cancel() })
        if let outcome { finish(outcome) }
    }

    /// The first result wins; the listener stops.
    private func finish(_ outcome: Result<String, Error>) {
        guard result == nil else { return }
        result = outcome
        listener.cancel()
        waiter?.resume(with: outcome)
        waiter = nil
    }
}
