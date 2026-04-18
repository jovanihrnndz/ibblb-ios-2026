import Foundation
import Observation

@MainActor
@Observable
final class EventsViewModel {
    var events: [Event] = []
    var proximosEventos: [ProximosEvento] = []
    var isLoading = false
    var errorMessage: String?

    @ObservationIgnored private let apiService: MobileAPIService
    @ObservationIgnored private var fetchTask: Task<Void, Never>?
    
    init(apiService: MobileAPIService = MobileAPIService()) {
        self.apiService = apiService
    }

    var featuredProximosEvento: ProximosEvento? {
        proximosEventos.first
    }
    
    func refresh() async {
        // Cancel previous task to prevent race conditions
        fetchTask?.cancel()
        
        fetchTask = Task { @MainActor in
            guard !Task.isCancelled else { return }
            isLoading = true
            errorMessage = nil

            do {
                async let fetchedEventsTask = apiService.fetchEvents()
                async let fetchedProximosTask = apiService.fetchProximosEventos(limit: 6)

                let fetchedEvents = try await fetchedEventsTask
                let fetchedProximos = try await fetchedProximosTask
                guard !Task.isCancelled else { return }
                let upcomingEvents = filterUpcomingEvents(fetchedEvents)
                self.events = upcomingEvents.sorted(by: { $0.startDate < $1.startDate })
                self.proximosEventos = fetchedProximos
            } catch {
                // Handle cancellation silently
                if error is CancellationError {
                    return
                }
                let nsError = error as NSError
                if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                    return
                }
                
                // Only show errors for actual failures
                print("⚠️ API error fetching events: \(error)")
                self.errorMessage = "No se pudieron cargar los eventos."
            }
            
            // Only update loading state if task wasn't cancelled
            if !Task.isCancelled {
                isLoading = false
            }
        }
        
        await fetchTask?.value
    }

    /// Filters events to only include upcoming ones.
    /// Uses endDate for multi-day events, or startDate if no endDate exists.
    /// Events happening today are included.
    private func filterUpcomingEvents(_ events: [Event]) -> [Event] {
        let startOfToday = Calendar.current.startOfDay(for: Date())

        return events.filter { event in
            // Use endDate if available (for multi-day events), otherwise use startDate
            let relevantDate = event.endDate ?? event.startDate
            return relevantDate >= startOfToday
        }
    }
}
