import CoreAudio
import Foundation

/// Listens to changes of audio devices, for both channels of a recording. Handlers run on the given queue.
final class DeviceWatcher {
    private let queue: DispatchQueue
    private var listeners: [(object: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)] = []

    static let system = AudioObjectID(kAudioObjectSystemObject)

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    func watch(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ handler: @escaping () -> Void) {
        var address = globalAddress(selector)
        let block: AudioObjectPropertyListenerBlock = { _, _ in handler() }
        if AudioObjectAddPropertyListenerBlock(object, &address, queue, block) == noErr {
            listeners.append((object, address, block))
        }
    }

    /// Stops listening to one object, such as a tap that is about to be removed.
    func forget(_ object: AudioObjectID) {
        remove { $0 == object }
    }

    func stop() {
        remove { _ in true }
    }

    private func remove(where matches: (AudioObjectID) -> Bool) {
        listeners.removeAll { listener in
            guard matches(listener.object) else { return false }
            var address = listener.address
            AudioObjectRemovePropertyListenerBlock(listener.object, &address, queue, listener.block)
            return true
        }
    }
}
