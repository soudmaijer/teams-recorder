import Combine

extension ObservableObject where Self: AnyObject, ObjectWillChangePublisher == ObservableObjectPublisher {
    /// Announces a change of this object whenever Settings or the downloaded models change.
    /// Views that show what `choices` comes from must update then. Keep the result as long as the object lives.
    @MainActor
    func forwardChanges(of settings: SettingsStore, and models: ModelLibrary) -> AnyCancellable {
        Publishers.Merge(settings.objectWillChange, models.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
    }
}
