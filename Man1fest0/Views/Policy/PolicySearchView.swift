//
//  PolicySearchView.swift
//  Man1fest0
//
//  (Updated to add scoped text search + selected-field empty toggle)
//

import SwiftUI

struct PolicySearchView: View {
    
    var server: String
    
    
    //  ########################################################################################
    //    EnvironmentObject
    //  ########################################################################################
    
    @EnvironmentObject var networkController: NetBrain
    @EnvironmentObject var progress: Progress
    @EnvironmentObject var layout: Layout
    @EnvironmentObject var xmlController: XmlBrain
    @EnvironmentObject var policyBrain: PolicyBrain
    
    
    @State private var searchString: String = ""
    // Focus state so Cmd-F can jump straight to the search field below.
    @FocusState private var searchFieldFocused: Bool
    // New: replace the previous simple searchField/searchForEmptyField with explicit controls:
    private enum TextSearchScope: String, CaseIterable {
        case title
        case all
        case selectedField
        case rawData
        var displayName: String {
            switch self {
            case .title: return "Title"
            case .all: return "All Fields"
            case .selectedField: return "Selected Field"
            case .rawData: return "Raw Data (Anywhere)"
            }
        }
    }
    @State private var textSearchScope: TextSearchScope = .title
    @State private var selectedFieldForFilter: SearchField = .generalName
    @State private var selectedFieldIsEmpty: Bool = false

    // ── Raw Data search ──────────────────────────────────────────────
    // "Raw Data (Anywhere)" searches a full JSON serialization of every
    // decoded PolicyDetailed record (every field the app knows about —
    // not just the specific columns exposed by `SearchField`). This is
    // a practical stand-in for "search the raw XML/JSON payload": the
    // decoded struct already contains everything the server returned
    // that the app models, and JSON-encoding it in memory is instant
    // (no network round-trip per policy is required), unlike fetching
    // each policy's raw XML individually which would be far too slow
    // to run across a whole list of policies.
    //
    // Keyed by jamfId -> pretty-printed JSON string. Rebuilt whenever
    // the detailed policies collection changes.
    @State private var rawDataCache: [Int: String] = [:]
    @State private var isBuildingRawDataCache: Bool = false
    // Debounces the search text so raw-data matching (a substring scan
    // across every cached policy's JSON) doesn't re-run on every
    // keystroke.
    @StateObject private var searchDebouncer = Debouncer()
    
    // Match-mode and case sensitivity
    enum MatchMode: String, CaseIterable {
        case contains
        case startsWith
        var displayName: String {
            switch self {
            case .contains: return "Contains"
            case .startsWith: return "Starts With"
            }
        }
    }
    @State private var matchMode: MatchMode = .contains
    @State private var caseSensitive: Bool = false

    // Optional second search line — same options as the first line, AND-combined with it.
    // Hidden (collapsed) by default and ignored unless `secondLineEnabled` is switched on.
    @State private var secondLineExpanded: Bool = false
    @State private var secondLineEnabled: Bool = false
    @State private var secondSearchString: String = ""
    @State private var secondTextSearchScope: TextSearchScope = .title
    @State private var secondSelectedFieldForFilter: SearchField = .generalName
    @State private var secondSelectedFieldIsEmpty: Bool = false
    @State private var secondMatchMode: MatchMode = .contains
    @State private var secondCaseSensitive: Bool = false
    // Trigger filters — each can be enabled and set to true/false. When disabled they are ignored.
    @State private var filterTriggerCheckinEnabled: Bool = false
    @State private var filterTriggerCheckinValue: Bool = false
    @State private var filterTriggerEnrollmentCompleteEnabled: Bool = false
    @State private var filterTriggerEnrollmentCompleteValue: Bool = false
    @State private var filterTriggerLoginEnabled: Bool = false
    @State private var filterTriggerLoginValue: Bool = false
    @State private var filterTriggerNetworkStateChangedEnabled: Bool = false
    @State private var filterTriggerNetworkStateChangedValue: Bool = false
    @State private var filterTriggerStartupEnabled: Bool = false
    @State private var filterTriggerStartupValue: Bool = false
    // UI state: whether the trigger filters disclosure is expanded and whether
    // non-matching items should be hidden when trigger filters are active.
    @State private var triggerFiltersExpanded: Bool = false
    @State private var hideNonMatchingWhenTriggerFiltersActive: Bool = true
    // When toggled, the policy list ScrollViewReader will scroll to the top
    @State private var scrollPolicyListToTopTrigger: Bool = false
    
    // Bulk actions for selected policies
    @State private var selectedPoliciesForActions = Set<Int?>()
    @State private var showActionsPanel: Bool = true
    @State private var policiesSelection = Set<Policy>()
    @State private var selectedActionsTab: Int = 0

    // Export format for the bulk "Export" action (XML or JSON)
    @State private var exportFormat: PolicyExportFormat = .xml

    // Category tab state
    @State private var selectedCategoryId: Int? = nil
    @State private var enableDisable: Bool = true

    // Icons tab state
    @State private var actionsIconFilter: String = ""
    @State private var actionsSelectedIcon: Icon? = nil
    @State private var actionsSelectedIconString: String = ""

    // XML Find & Replace tab state
    @State private var xmlFRSearch: String = ""
    @State private var xmlFRReplacement: String = ""
    @State private var xmlFRShowPreview: Bool = false
    @State private var xmlFRShowResults: Bool = false
    
    @State var policiesMatchingItems: [Int] = []
    @State var policiesMissingItems: [Int] = []
    @State var policyName = ""
    @State var policyID: Int = 0
    @State private var selectedResourceType = ResourceType.policyDetail
    @State private var shouldAutoRefreshAfterReplaceUpload: Bool = false
    
    
    @State var newSelfServiceName = ""

    // Draggable separator state: user-adjustable height of the Actions Panel.
    // The ScrollView above expands to fill the remaining space.
    @State private var actionsPanelHeight: CGFloat = 380
    private let actionsPanelMinHeight: CGFloat = 140
    private let actionsPanelMaxHeight: CGFloat = 900
    @State private var dragStartHeight: CGFloat? = nil
    // Measured layout sizes, used to clamp the Actions Panel so the stack never
    // overflows the window (overflow is what pushed the list over the search controls).
    @State private var availableHeight: CGFloat = 0
    @State private var controlsHeight: CGFloat = 0
    private let minPolicyListHeight: CGFloat = 120
    private let separatorAllowance: CGFloat = 60

    /// Actions Panel height actually used for layout: the user's preferred height,
    /// reduced if needed so the search controls and a minimum list height still fit.
    private var effectiveActionsPanelHeight: CGFloat {
        guard availableHeight > 0 else { return actionsPanelHeight }
        let room = availableHeight - controlsHeight - minPolicyListHeight - separatorAllowance
        return max(80, min(actionsPanelHeight, room))
    }

    // Prevent tiny measurement jitter from causing repeated layout/update loops.
    private func setMeasuredHeight(_ value: CGFloat, target: inout CGFloat, epsilon: CGFloat = 0.5) {
        if Swift.abs(target - value) > epsilon {
            target = value
        }
    }
    
    //  ########################################################################################
    //    SELECTIONS
    //  ########################################################################################
    
    @State var selection = Set<PolicyDetailed>()
    @State var selectionMatching = ""
    @State var selectionMissing = ""
    @State var iconFilter = ""
    @State var selectedIcon: Icon? = Icon(id: 0, url: "", name: "")
    @State var selectedIconString = ""
    
    // Value-driven navigation for the detail view. Using a single, state-driven
    // NavigationLink avoids a SwiftUI bug where many eager NavigationLinks inside a
    // ScrollView/LazyVStack can misfire and activate the first link's destination
    // (which made the 1st policy in the list appear to be selected erroneously).
    @State private var detailNavPolicy: PolicyDetailed? = nil
    @State private var isDetailNavActive: Bool = false
    
    // Identifiable wrapper so ForEach can use the pairs directly as data
    private struct MatchedPolicyPair: Identifiable {
        let policy: PolicyDetailed
        let isHighlighted: Bool
        var id: UUID { policy.id }
    }
    
    // Cached matched pairs so matching logic runs once per update
    @State private var matchedPolicyPairsState: [MatchedPolicyPair] = []
    
    // Compute matched policies (policy + isHighlighted)
    private func computeMatchedPairs() -> [MatchedPolicyPair] {
        let detailed = networkController.allPoliciesDetailed
        print("computeMatchedPairs: allPoliciesDetailed count=\(detailed.count)")
        let nonNil = detailed.compactMap { $0 }
        print("computeMatchedPairs: non-nil detailed count=\(nonNil.count); allPoliciesConverted count=\(networkController.allPoliciesConverted.count)")
        let pairs = nonNil.map { policy in
            let isHighlighted = isPolicyMatch(policy)
            return MatchedPolicyPair(policy: policy, isHighlighted: isHighlighted)
        }
        return pairs
        
       
// Previously we filtered out non-highlights here which hid all items when filters matched none.
// Return all pairs so the UI can display every policy and use `isHighlighted` only for styling.
 
    }

    // Helper to update matching IDs (and sync to NetBrain if desired)
    private func updateMatchingIDs() {
        let pairs = computeMatchedPairs()
        print("updateMatchingIDs: computed pairs=\(pairs.count)")
        // update cached pairs used by the view
        matchedPolicyPairsState = pairs
        // update ids to only include highlighted (matching) policies
        let ids = pairs.filter { $0.isHighlighted }.compactMap { $0.policy.general?.jamfId }
        policiesMatchingItems = ids
        networkController.policiesMatchingItems = ids
        // Auto-select matching policies in the checkbox state (convert to Optional for Set<Int?>)
        selectedPoliciesForActions = Set(ids.map { Optional($0) })
    }

    // MARK: - Raw Data search support
    //
    // Builds (or rebuilds) `rawDataCache`, a jamfId -> pretty-printed JSON
    // dictionary covering every field of every decoded detailed policy.
    // Runs off the main thread since encoding a few thousand policies can
    // take a moment; the UI shows a small "Indexing…" hint meanwhile.
    private func buildRawDataCache() {
        let policies = networkController.allPoliciesDetailed.compactMap { $0 }
        guard !policies.isEmpty else {
            rawDataCache = [:]
            return
        }
        isBuildingRawDataCache = true
        DispatchQueue.global(qos: .userInitiated).async {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            var cache: [Int: String] = [:]
            cache.reserveCapacity(policies.count)
            for policy in policies {
                guard let jamfId = policy.general?.jamfId else { continue }
                if let data = try? encoder.encode(policy),
                   let json = String(data: data, encoding: .utf8) {
                    cache[jamfId] = json
                }
            }
            DispatchQueue.main.async {
                self.rawDataCache = cache
                self.isBuildingRawDataCache = false
                // Re-evaluate matches now the cache is ready (most relevant
                // when the user is actively using the Raw Data scope).
                if self.textSearchScope == .rawData || (self.secondLineEnabled && self.secondTextSearchScope == .rawData) {
                    self.updateMatchingIDs()
                }
            }
        }
    }

    /// Builds the raw-data cache if the second search line needs it and it hasn't been built yet.
    private func ensureRawCacheForSecondLine() {
        if secondLineEnabled && secondTextSearchScope == .rawData && rawDataCache.isEmpty && !isBuildingRawDataCache {
            buildRawDataCache()
        }
    }

    /// Manually triggers a full refresh of the data behind the Raw Data search.
    /// Re-fetches detailed policy records from the server (retrying any that
    /// previously failed and picking up any that changed or were added since
    /// the last fetch), then rebuilds the raw-data JSON cache and re-evaluates
    /// matches. Use this when data you know exists on the server isn't
    /// appearing in Raw Data search results.
    private func refreshRawDataSource() {
        guard !networkController.isFetchingDetailedPolicies else {
            networkController.messageStore?.show("Refresh already in progress…", level: .info)
            return
        }
        networkController.messageStore?.show(
            "Refreshing policy data…",
            level: .info,
            details: "Re-fetching \(networkController.allPoliciesConverted.count) policies",
            showSpinner: true
        )
        Task {
            do {
                try await networkController.getAllPoliciesDetailed(
                    server: server,
                    authToken: networkController.authToken,
                    policies: networkController.allPoliciesConverted
                )
                await MainActor.run {
                    networkController.fetchedDetailedPolicies = true
                    buildRawDataCache()
                    updateMatchingIDs()
                    networkController.messageStore?.show("Policy data refreshed", level: .success)
                }
            } catch {
                await MainActor.run {
                    networkController.messageStore?.show("Failed to refresh policy data", level: .error, details: error.localizedDescription)
                }
            }
        }
    }

    /// Returns up to `maxSnippets` short excerpts of the policy's raw JSON
    /// surrounding each occurrence of the current search string, so the
    /// user can see *where* the string occurs without viewing the entire
    /// record. Returns an empty array if there's no cached data or no match.
    private func rawDataSnippets(for policy: PolicyDetailed, contextLength: Int = 50, maxSnippets: Int = 3) -> [String] {
        let trimmed = searchString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let jamfId = policy.general?.jamfId,
              let raw = rawDataCache[jamfId] else { return [] }

        let options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
        var snippets: [String] = []
        var searchStart = raw.startIndex
        while snippets.count < maxSnippets,
              searchStart < raw.endIndex,
              let range = raw.range(of: trimmed, options: options, range: searchStart..<raw.endIndex) {
            let start = raw.index(range.lowerBound, offsetBy: -contextLength, limitedBy: raw.startIndex) ?? raw.startIndex
            let end = raw.index(range.upperBound, offsetBy: contextLength, limitedBy: raw.endIndex) ?? raw.endIndex
            var snippet = String(raw[start..<end])
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // Collapse repeated whitespace left over from pretty-printed JSON indentation.
            while snippet.contains("  ") { snippet = snippet.replacingOccurrences(of: "  ", with: " ") }
            if start != raw.startIndex { snippet = "…" + snippet }
            if end != raw.endIndex { snippet = snippet + "…" }
            snippets.append(snippet)
            searchStart = range.upperBound
        }
        return snippets
    }

    /// Downloads a single policy (in the chosen export format) so the user
    /// can examine a raw-data match more closely.
    private func downloadPolicyForInspection(jamfId: Int) {
        progress.showProgress()
        ASyncFileDownloader.downloadFileAsyncAuth(
            objectID: jamfId,
            resourceType: .policies,
            server: server,
            authToken: networkController.authToken,
            format: exportFormat,
            notifyOnCompletion: true
        ) { path, error in
            DispatchQueue.main.async {
                progress.waitForABit()
                if let path {
                    networkController.messageStore?.show("Policy \(jamfId) downloaded", level: .success, details: path)
                } else if let error {
                    networkController.messageStore?.show("Download failed for policy \(jamfId)", level: .error, details: error.localizedDescription)
                }
            }
        }
    }

    // Export currently-displayed search results to CSV in the user's Downloads folder.
    private func exportCSV() {
        let pairs = displayedPairs
        // Build CSV header
        var csv = "jamfId,name,selfServiceDisplayName,selfServiceDescription,enabled,packages,scripts,scopeSummary\n"

        func escapeCSV(_ s: String?) -> String {
            guard let s = s else { return "" }
            let escaped = s.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }

        for pair in pairs {
            let policy = pair.policy
            let id: String
            if let jamfId = policy.general?.jamfId { id = String(jamfId) } else { id = "" }
            let name: String = policy.general?.name ?? ""
            let ssName: String
            if let sName = policy.self_service?.selfServiceDisplayName { ssName = sName } else { ssName = "" }
            let ssDesc: String
            if let sDesc = policy.self_service?.selfServiceDescription { ssDesc = sDesc } else { ssDesc = "" }
            let enabled: String
            if let en = policy.general?.enabled { enabled = String(en) } else { enabled = "" }

            let packages = (policy.package_configuration?.packages.compactMap { $0.name } ?? []).joined(separator: "; ")
            let scripts = (policy.scripts?.compactMap { $0.name } ?? []).joined(separator: "; ")

            // Simple scope summary: concatenate common scope names/counts
            var scopeParts: [String] = []
            if let comps = policy.scope?.computers, !comps.isEmpty { scopeParts.append("computers:[\(comps.compactMap { $0.name }.joined(separator: ", "))]") }
            if let cgs = policy.scope?.computerGroups, !cgs.isEmpty { scopeParts.append("computerGroups:[\(cgs.compactMap { $0.name ?? "" }.joined(separator: ", "))]") }
            if let blds = policy.scope?.buildings, !blds.isEmpty { scopeParts.append("buildings:[\(blds.compactMap { $0.name }.joined(separator: ", "))]") }
            if let depts = policy.scope?.departments, !depts.isEmpty { scopeParts.append("departments:[\(depts.compactMap { $0.name }.joined(separator: ", "))]") }
            if let limitToUsers = policy.scope?.limitToUsers?.users, !limitToUsers.isEmpty { scopeParts.append("limitToUsers:[\(limitToUsers.compactMap { $0.name }.joined(separator: ", "))]") }
            if let limitations = policy.scope?.limitations?.users, !limitations.isEmpty { scopeParts.append("limitations:[\(limitations.compactMap { $0.name }.joined(separator: ", "))]") }
            if let excl = policy.scope?.exclusions, ((excl.computers?.isEmpty == false) || (excl.computerGroups?.isEmpty == false) || (excl.buildings?.isEmpty == false) || (excl.departments?.isEmpty == false) || (excl.users?.isEmpty == false)) {
                var exParts: [String] = []
                if let exclComps = excl.computers, !exclComps.isEmpty { exParts.append("computers:[\(exclComps.compactMap { $0.name }.joined(separator: ", "))]") }
                if let exclCompGrps = excl.computerGroups, !exclCompGrps.isEmpty { exParts.append("computerGroups:[\(exclCompGrps.compactMap { $0.name ?? "" }.joined(separator: ", "))]") }
                if let exclBuildings = excl.buildings, !exclBuildings.isEmpty { exParts.append("buildings:[\(exclBuildings.compactMap { $0.name }.joined(separator: ", "))]") }
                if let exclDepartments = excl.departments, !exclDepartments.isEmpty { exParts.append("departments:[\(exclDepartments.compactMap { $0.name }.joined(separator: ", "))]") }
                if let exclUsers = excl.users, !exclUsers.isEmpty { exParts.append("users:[\(exclUsers.compactMap { $0.name }.joined(separator: ", "))]") }
                scopeParts.append("exclusions:[\(exParts.joined(separator: "; "))]")
            }
            let scopeSummary = scopeParts.joined(separator: " | ")

            let row = [id, name, ssName, ssDesc, enabled, packages, scripts, scopeSummary].map { escapeCSV($0) }.joined(separator: ",")
            csv += row + "\n"
        }

        // Destination: Downloads folder with timestamped filename
        let tsFormatter = DateFormatter()
        tsFormatter.dateFormat = "yyyyMMdd-HHmmss"
        let filename = "policy_search_results_\(tsFormatter.string(from: Date())).csv"

        let fm = FileManager.default
        var destinationURL: URL?
        if let downloads = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first {
            destinationURL = downloads.appendingPathComponent(filename)
        } else {
            // fallback to documents directory
            destinationURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent(filename)
        }

        guard let dest = destinationURL else {
            let err = NSError(domain: "Man1fest0", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to determine a destination folder for export."])
            networkController.publishError(err, title: "CSV Export Failed")
            return
        }

        do {
            try csv.data(using: .utf8)?.write(to: dest)
            // Notify user if message store available
            DispatchQueue.main.async {
                networkController.messageStore?.show("Exported CSV", level: .success, details: dest.path)
            }
            print("Exported CSV to: \(dest.path)")
        } catch {
            print("CSV export failed: \(error)")
            networkController.publishError(error, title: "CSV Export Failed")
        }
    }
    
    // Computed displayed pairs depending on active filter
    private var displayedPairs: [MatchedPolicyPair] {
        let trimmedSearch = searchString.trimmingCharacters(in: .whitespacesAndNewlines)
        // Consider trigger-enabled filters as an active filter only when the
        // user has chosen to hide non-matching items for trigger filters.
        let anyTriggerEnabled = filterTriggerCheckinEnabled || filterTriggerEnrollmentCompleteEnabled || filterTriggerLoginEnabled || filterTriggerNetworkStateChangedEnabled || filterTriggerStartupEnabled
        let triggerShouldFilter = anyTriggerEnabled && hideNonMatchingWhenTriggerFiltersActive
        let activeFilter = !trimmedSearch.isEmpty || selectedFieldIsEmpty || matchMode != .contains || caseSensitive || triggerShouldFilter || secondLineIsActive
        if activeFilter {
            return matchedPolicyPairsState.filter { pair in
                // If trigger-based filtering is active but search text is empty, ensure
                // only highlighted items (which include trigger matches) are shown.
                // Otherwise keep original behaviour of filtering to highlighted items.
                return pair.isHighlighted
            }
        }
        return matchedPolicyPairsState
    }

    // NOTE: `body` was previously one very large expression, which made the
    // Swift type-checker time out ("unable to type-check this expression in
    // reasonable time"). It has been split into small, explicitly-typed
    // computed properties and helper functions below so each piece can be
    // checked independently by the compiler.
    var body: some View {
        GeometryReader { geo in
        VStack(spacing: 0) {
            searchControlsSection
                // Never let the policy list compress (and hide) the search controls,
                // e.g. when the second search line is expanded.
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .background(
                    GeometryReader { controlsGeo in
                        Color.clear
                            .onAppear {
                                setMeasuredHeight(controlsGeo.size.height, target: &controlsHeight)
                            }
                            .onChange(of: controlsGeo.size.height) { newHeight in
                                setMeasuredHeight(newHeight, target: &controlsHeight)
                            }
                    }
                )
            policyListSection
                .frame(minHeight: 0, maxHeight: .infinity)
                .clipped()
            actionsPanelSection

            if progress.showProgressView == true {
                ProgressView { Text("Processing") }
                    .padding(8)
            }
        }
        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        .clipped()
        .onAppear {
            setMeasuredHeight(geo.size.height, target: &availableHeight)
        }
        .onChange(of: geo.size.height) { newHeight in
            setMeasuredHeight(newHeight, target: &availableHeight)
        }
        }
        .onAppear(perform: handleOnAppear)
        .onChange(of: searchString) { _ in
            searchDebouncer.debounce(interval: 0.3) { updateMatchingIDs() }
        }
        .onChange(of: textSearchScope) { newScope in
            if newScope == .rawData && rawDataCache.isEmpty {
                buildRawDataCache()
            }
            updateMatchingIDs()
        }
        .onChange(of: selectedFieldForFilter) { _ in updateMatchingIDs() }
        .onChange(of: selectedFieldIsEmpty) { _ in updateMatchingIDs() }
        .onChange(of: matchMode) { _ in updateMatchingIDs() }
        .onChange(of: caseSensitive) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerCheckinEnabled) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerCheckinValue) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerEnrollmentCompleteEnabled) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerEnrollmentCompleteValue) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerLoginEnabled) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerLoginValue) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerNetworkStateChangedEnabled) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerNetworkStateChangedValue) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerStartupEnabled) { _ in updateMatchingIDs() }
        .onChange(of: filterTriggerStartupValue) { _ in updateMatchingIDs() }
        // Second search line
        .onChange(of: secondLineEnabled) { _ in
            ensureRawCacheForSecondLine()
            updateMatchingIDs()
        }
        .onChange(of: secondSearchString) { _ in
            searchDebouncer.debounce(interval: 0.3) { updateMatchingIDs() }
        }
        .onChange(of: secondTextSearchScope) { _ in
            ensureRawCacheForSecondLine()
            updateMatchingIDs()
        }
        .onChange(of: secondSelectedFieldForFilter) { _ in updateMatchingIDs() }
        .onChange(of: secondSelectedFieldIsEmpty) { _ in updateMatchingIDs() }
        .onChange(of: secondMatchMode) { _ in updateMatchingIDs() }
        .onChange(of: secondCaseSensitive) { _ in updateMatchingIDs() }
        .onReceive(networkController.$allPoliciesDetailed.receive(on: DispatchQueue.main)) { _ in
            buildRawDataCache()
            updateMatchingIDs()
        }
        .onReceive(networkController.$allPoliciesConverted.receive(on: DispatchQueue.main)) { _ in updateMatchingIDs() }
        // Respond to app-level menu commands for view/layout control
        .onReceive(NotificationCenter.default.publisher(for: .toggleTriggerFilters)) { _ in
            triggerFiltersExpanded.toggle()
        }
        .onReceive(NotificationCenter.default.publisher(for: .resetViewSpacing)) { _ in
            // Reset actions panel height to a sensible midpoint and refresh layout
            // Split the space below the search controls evenly between the list and the Actions Panel
            withAnimation {
                let remaining = availableHeight - controlsHeight - separatorAllowance
                if remaining > 0 {
                    actionsPanelHeight = max(actionsPanelMinHeight, min(actionsPanelMaxHeight, remaining / 2.0))
                } else {
                    actionsPanelHeight = actionsPanelMinHeight
                }
            }
            updateMatchingIDs()
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleHideNonMatchingWhenTriggers)) { _ in
            hideNonMatchingWhenTriggerFiltersActive.toggle()
            updateMatchingIDs()
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleActionsPanel)) { _ in
            showActionsPanel.toggle()
        }
        .onChange(of: policyBrain.replacePoliciesInProgress) { inProgress in
            // Auto-refresh once replacement uploads complete.
            if !inProgress && shouldAutoRefreshAfterReplaceUpload {
                shouldAutoRefreshAfterReplaceUpload = false
                networkController.messageStore?.show(
                    "Replacement upload complete",
                    level: .success,
                    details: "Refreshing policy data to show latest server changes.",
                    showSpinner: true
                )
                refreshRawDataSource()
            }
        }
    }

    // MARK: - onAppear (extracted so `body` stays small enough for the type-checker)
    private func handleOnAppear() {
            // If basic policies are missing, try fetching them so the list can show something
            if networkController.allPoliciesConverted.isEmpty {
                print("PolicySearchView: allPoliciesConverted empty onAppear — fetching basic policies")
                Task {
                    do {
                        try await networkController.getAllPolicies(server: server)
                        updateMatchingIDs()
                    } catch {
                        print("PolicySearchView: failed to fetch basic policies: \(error)")
                    }
                }
            }

            // If detailed policies haven't been fetched, fetch them (existing behavior)
            if networkController.fetchedDetailedPolicies == false {
                print("fetchedDetailedPolicies is set to false - running getAllPoliciesDetailed")
                if networkController.allPoliciesDetailed.count < networkController.allPoliciesConverted.count {
                    print("fetching detailed policies")
                    progress.showProgress()
                    Task {
                        try await networkController.getAllPoliciesDetailed(server: server, authToken: networkController.authToken, policies: networkController.allPoliciesConverted)
                    }
                    progress.waitForABit()
                    networkController.fetchedDetailedPolicies = true
                } else {
                    print("Download complete")
                }
            } else {
                print("fetchedDetailedPolicies has run")
            }
            
            
            if networkController.allIconsDetailed.count <= 1 {
                print("allIconsDetailed is:\(networkController.allIconsDetailed.count) - extracting from policies")
                // Icons are sourced from the detailed policies (which contain the icon URLs).
                // getAllPoliciesDetailed extracts them automatically as they load; this is a
                // fallback for any policies already in memory.
                networkController.extractIconsFromDetailedPolicies()
            } else {
                print("allIconsDetailed already populated: \(networkController.allIconsDetailed.count)")
            }
            
            
            
        
            
            // Update the matching IDs when the view appears
            updateMatchingIDs()
    }

    // MARK: - Search controls (extracted subview)
    private var searchControlsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Search...", text: $searchString)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .frame(maxWidth: 300)
                
                // Text search scope segmented control
                Picker("", selection: $textSearchScope) {
                    ForEach(TextSearchScope.allCases, id: \.self) { scope in
                        Text(scope.displayName)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .frame(maxWidth: 420)
                
                // Selected-field picker (used when scope is .selectedField, or to choose
                // which field the "Selected Field is Empty" toggle checks — independent
                // of the text-search scope, so it stays enabled in Raw Data mode too).
                Picker("Field", selection: $selectedFieldForFilter) {
                    ForEach(SearchField.allCases.filter { $0 != .all }, id: \.self) { field in
                        Text(field.displayName)
                    }
                }
                .pickerStyle(MenuPickerStyle())
                .help(textSearchScope == .rawData ? "Only used with 'Selected Field is Empty' in Raw Data mode — Raw Data itself searches every field." : "")
                
                // Export CSV button for the current search results
                Button(action: {
                    exportCSV()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down")
                        Text("Export CSV")
                    }
                }
                .tint(.green)
                .buttonStyle(.borderedProminent)
                .shadow(color: .gray, radius: 2, x: 0, y: 2)

                // Always-visible manual refresh for policy/detailed search data.
                Button(action: { refreshRawDataSource() }) {
                    HStack(spacing: 6) {
                        if networkController.isFetchingDetailedPolicies {
                            ProgressView().scaleEffect(0.7).frame(width: 14, height: 14)
                        } else {
                            Image(systemName: "arrow.clockwise.circle.fill").frame(width: 14, height: 14)
                        }
                        Text("Refresh Policy Data")
                    }
                }
                .tint(.blue)
                .buttonStyle(.borderedProminent)
                .disabled(networkController.isFetchingDetailedPolicies)
                .help("Re-fetch detailed policy data from the server and rebuild the search index.")
                //                    .help("Export policy summary data to a CSV file.")
                Spacer()
            }
            
            HStack {
                // Match mode segmented control (Contains / Starts With)
                Picker("Mode", selection: $matchMode) {
                    ForEach(MatchMode.allCases, id: \.self) { mode in
                        Text(mode.displayName)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .frame(maxWidth: 240)
                
                // Case sensitivity toggle
                Toggle(isOn: $caseSensitive) {
                    Text("Case")
                }
                .toggleStyle(SwitchToggleStyle())
                
                // Toggle to check selected field is empty. Can be combined with text search scope.
                Toggle(isOn: $selectedFieldIsEmpty) {
                    Text("Selected Field is Empty")
                }
                .toggleStyle(SwitchToggleStyle())
                
                Spacer()
                
                // Trigger filters: a compact button on the same row that opens a popover.
                // A popover floats above the layout, so it can never push or hide other controls.
                Button {
                    triggerFiltersExpanded.toggle()
                } label: {
                    Label("Trigger Filters", systemImage: triggerFiltersExpanded ? "chevron.down" : "chevron.right")
                }
                .help("Filter by policy trigger values (optional)")
                .popover(isPresented: $triggerFiltersExpanded, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Hide non-matching items when trigger filters active", isOn: $hideNonMatchingWhenTriggerFiltersActive)
                            .font(.caption)
                            .help("If enabled (default) items that don't match the selected trigger filters will be hidden when trigger filters are active")
                        
                        HStack(spacing: 8) {
                            Toggle("Checkin", isOn: $filterTriggerCheckinEnabled)
                            Picker("", selection: $filterTriggerCheckinValue) {
                                Text("True").tag(true)
                                Text("False").tag(false)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 120)
                            .disabled(!filterTriggerCheckinEnabled)
                        }
                        
                        HStack(spacing: 8) {
                            Toggle("Enrollment Complete", isOn: $filterTriggerEnrollmentCompleteEnabled)
                            Picker("", selection: $filterTriggerEnrollmentCompleteValue) {
                                Text("True").tag(true)
                                Text("False").tag(false)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 120)
                            .disabled(!filterTriggerEnrollmentCompleteEnabled)
                        }
                        
                        HStack(spacing: 8) {
                            Toggle("Login", isOn: $filterTriggerLoginEnabled)
                            Picker("", selection: $filterTriggerLoginValue) {
                                Text("True").tag(true)
                                Text("False").tag(false)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 120)
                            .disabled(!filterTriggerLoginEnabled)
                        }
                        
                        HStack(spacing: 8) {
                            Toggle("Network State Changed", isOn: $filterTriggerNetworkStateChangedEnabled)
                            Picker("", selection: $filterTriggerNetworkStateChangedValue) {
                                Text("True").tag(true)
                                Text("False").tag(false)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 120)
                            .disabled(!filterTriggerNetworkStateChangedEnabled)
                        }
                        
                        HStack(spacing: 8) {
                            Toggle("Startup", isOn: $filterTriggerStartupEnabled)
                            Picker("", selection: $filterTriggerStartupValue) {
                                Text("True").tag(true)
                                Text("False").tag(false)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 120)
                            .disabled(!filterTriggerStartupEnabled)
                        }
                    }
                    .padding(12)
                    .frame(minWidth: 380)
                }
                .onChange(of: triggerFiltersExpanded) { _ in
                    updateMatchingIDs()
                }
            }
            
            // Optional second search line (collapsed and inactive by default)
            secondSearchLineSection
            
                // Raw Data mode hint / indexing indicator
                if textSearchScope == .rawData {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            if isBuildingRawDataCache {
                                ProgressView().scaleEffect(0.6)
                                Text("Indexing \(networkController.allPoliciesDetailed.compactMap { $0 }.count) policies for raw search…")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            } else {
                                Image(systemName: "info.circle")
                                    .foregroundColor(.secondary)
                                    .font(.caption)
                                Text("Searches every field of each policy (raw JSON), including data not shown as a column below. Matching text is shown as a snippet under each result.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            // Manual refresh: re-fetches detailed policy data from the server and
                            // rebuilds the raw-data search index. Use this if data you know exists
                            // isn't appearing in Raw Data results.
                            Button(action: { refreshRawDataSource() }) {
                                HStack(spacing: 4) {
                                    if networkController.isFetchingDetailedPolicies {
                                        ProgressView().scaleEffect(0.7).frame(width: 14, height: 14)
                                    } else {
                                        Image(systemName: "arrow.clockwise.circle.fill").frame(width: 14, height: 14)
                                    }
                                    Text("Refresh Data")
                                }
                            }
                            .font(.caption)
                            .buttonStyle(.borderedProminent)
                            .tint(.blue)
                            .disabled(networkController.isFetchingDetailedPolicies || isBuildingRawDataCache)
                            .help("Re-fetch detailed policy data from the server and rebuild the raw search index. Use this if data you know exists isn't showing up.")
                        }
                        
                        // Diagnostic: shows how many detailed policies are currently indexed and
                        // whether any failed to fetch, explaining why some data might be missing.
                        if networkController.detailedPoliciesProgress.loaded < networkController.detailedPoliciesProgress.expected
                            || !networkController.detailedPoliciesProgress.failedIDs.isEmpty {
                            let progressInfo = networkController.detailedPoliciesProgress
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle")
                                    .foregroundColor(.orange)
                                    .font(.caption2)
                                Text(progressInfo.failedIDs.isEmpty
                                     ? "Indexed \(progressInfo.loaded) of \(progressInfo.expected) policies."
                                     : "Indexed \(progressInfo.loaded) of \(progressInfo.expected) policies — \(progressInfo.failedIDs.count) failed to load. Tap Refresh Data to retry.")
                                .font(.caption2)
                                .foregroundColor(.orange)
                            }
                        }
                    }
                }
        }
        .padding()
    }

    // MARK: - Second search line (extracted subview)
    private var secondSearchLineSection: some View {
        DisclosureGroup(isExpanded: $secondLineExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField("Refine search...", text: $secondSearchString)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .frame(maxWidth: 300)

                    Picker("", selection: $secondTextSearchScope) {
                        ForEach(TextSearchScope.allCases, id: \.self) { scope in
                            Text(scope.displayName)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .frame(maxWidth: 420)

                    Picker("Field", selection: $secondSelectedFieldForFilter) {
                        ForEach(SearchField.allCases.filter { $0 != .all }, id: \.self) { field in
                            Text(field.displayName)
                        }
                    }
                    .pickerStyle(MenuPickerStyle())

                    Spacer()
                }

                HStack {
                    Picker("Mode", selection: $secondMatchMode) {
                        ForEach(MatchMode.allCases, id: \.self) { mode in
                            Text(mode.displayName)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .frame(maxWidth: 240)

                    Toggle(isOn: $secondCaseSensitive) { Text("Case") }
                        .toggleStyle(SwitchToggleStyle())

                    Toggle(isOn: $secondSelectedFieldIsEmpty) { Text("Selected Field is Empty") }
                        .toggleStyle(SwitchToggleStyle())

                    Spacer()
                }
            }
            .disabled(!secondLineEnabled)
            .opacity(secondLineEnabled ? 1.0 : 0.5)
            .padding(.top, 4)
        } label: {
            HStack(spacing: 8) {
                Text("Second Search Line")
                    .font(.subheadline)
                Toggle("Enable", isOn: $secondLineEnabled)
                    .toggleStyle(SwitchToggleStyle())
                    .controlSize(.small)
                    .help("When enabled, results must also match this second line (combined with the first line)")
                if secondLineIsActive {
                    Text("Active")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
            }
        }
    }

    // MARK: - Policy list (extracted subview)
    private var policyListSection: some View {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        // Top anchor so we can scroll the list to reveal the controls above
                        Color.clear.frame(height: 0).id("policyListTop")
                    if matchedPolicyPairsState.isEmpty {
                        // If there are basic policies available but no detailed policies, show a basic list and allow fetching details
                        if !networkController.allPoliciesConverted.isEmpty && networkController.allPoliciesDetailed.isEmpty {
                            VStack(alignment: .leading) {
                                Text("Detailed policies not loaded yet — showing basic policy list")
                                    .foregroundColor(.secondary)
                                Text("Total basic policies: \(networkController.allPoliciesConverted.count)")
                                    .foregroundColor(.secondary)

                                // Show a simple list of basic policies
                                ForEach(networkController.allPoliciesConverted, id: \.jamfId) { p in
                                    HStack {
                                        Text(p.name)
                                            .font(.body)
                                        Spacer()
                                        Text("id: \(p.jamfId ?? 0)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(.vertical, 6)
                                    .padding(.horizontal)
                                }

                                HStack {
                                    Button("Fetch detailed policies") {
                                        progress.showProgress()
                                        Task {
                                            do {
                                                try await networkController.getAllPoliciesDetailed(server: server, authToken: networkController.authToken, policies: networkController.allPoliciesConverted)
                                                networkController.fetchedDetailedPolicies = true
                                                updateMatchingIDs()
                                            } catch {
                                                print("Error fetching detailed policies: \(error)")
                                            }
                                            progress.waitForABit()
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.blue)

                                    Spacer()
                                }
                                .padding(.top)
                            }
                            .padding()
                        } else {
                            // helpful placeholder so user knows why nothing is showing
                            VStack(alignment: .leading) {
                                Text("No detailed policies loaded")
                                    .foregroundColor(.secondary)
                                Text("allPoliciesDetailed.count = \(networkController.allPoliciesDetailed.count)")
                                    .foregroundColor(.secondary)
                                Text("allPoliciesConverted.count = \(networkController.allPoliciesConverted.count)")
                                    .foregroundColor(.secondary)
                            }
                            .padding()
                        }
                    }
                    // Show only filtered (matching) policies and use the model's Identifiable id
                    ForEach(displayedPairs) { pair in
                        HStack(spacing: 8) {
                            // Checkbox for selecting policy for actions
                            Button(action: {
                                let jamfId = pair.policy.general?.jamfId
                                if selectedPoliciesForActions.contains(jamfId) {
                                    selectedPoliciesForActions.remove(jamfId)
                                } else {
                                    selectedPoliciesForActions.insert(jamfId)
                                }
                            }) {
                                Image(systemName: selectedPoliciesForActions.contains(pair.policy.general?.jamfId) ? "checkmark.square.fill" : "square")
                                    .foregroundColor(selectedPoliciesForActions.contains(pair.policy.general?.jamfId) ? .blue : .secondary)
                                    .font(.system(size: 18))
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                            .help("Select policy for bulk actions")
                            
                            PolicyRowView(policy: pair.policy)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(pair.isHighlighted ? Color.white.opacity(0.12) : Color.clear)
                                .cornerRadius(6)
                                .padding(.leading, 4)
                                .contentShape(Rectangle())
                            
                            // Use a Button that drives a single shared NavigationLink (see
                            // detailNavPolicy/isDetailNavActive). This guarantees the tapped
                            // policy is the one shown, avoiding the eager-NavigationLink misfire.
                            Button(action: {
                                detailNavPolicy = pair.policy
                                isDetailNavActive = true
                            }) {
                                Image(systemName: "arrow.right.circle")
                                    .imageScale(.large)
                                    .foregroundColor(.secondary)
                                    .padding(.trailing)
                            }
                            .buttonStyle(.plain)
                            .help("Open this policy's detail view")
                        }
                        .frame(maxWidth: .infinity)
                     }
                }
                .padding(.vertical)
            }
            // Single, state-driven navigation destination for the whole list. Only one
            // NavigationLink exists, so the correct (tapped) policy is always shown.
            .background(
                NavigationLink(
                    isActive: $isDetailNavActive,
                    destination: {
                            if let navPolicy = detailNavPolicy {
                                    PolicyDetailView(server: server, policy: {
                                        var basicPolicy = Policy(name: navPolicy.general?.name ?? "")
                                        basicPolicy.jamfId = navPolicy.general?.jamfId
                                        return basicPolicy
                                    }(), policyID: navPolicy.general?.jamfId ?? 0)
                                } else {
                            EmptyView()
                        }
                    },
                    label: { EmptyView() }
                )
                .hidden()
            )
            .onChange(of: scrollPolicyListToTopTrigger) { _ in
                withAnimation { scrollProxy.scrollTo("policyListTop", anchor: .top) }
            }
        }
    }

    // MARK: - Actions panel (extracted subview)
    @ViewBuilder
    private var actionsPanelSection: some View {
        if !selectedPoliciesForActions.isEmpty {
                // Draggable separator — drag up/down to resize the Actions Panel.
                // Only shown when the panel is expanded (nothing to resize when collapsed).
                if showActionsPanel {
                ZStack {
                    // Wider invisible hit area for easier grabbing
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: 14)
                        .contentShape(Rectangle())
                    // Visible handle
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.secondary.opacity(0.45))
                        .frame(width: 44, height: 4)
                }
                .padding(.horizontal)
                .help("Drag to resize the Actions Panel")
                #if os(macOS)
                .onHover { inside in
                    if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
                }
                #endif
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            if dragStartHeight == nil { dragStartHeight = effectiveActionsPanelHeight }
                            // Dragging up (negative translation.height) should increase the
                            // Actions Panel height; dragging down should decrease it.
                            let proposed = (dragStartHeight ?? effectiveActionsPanelHeight) - value.translation.height
                            actionsPanelHeight = min(actionsPanelMaxHeight, max(actionsPanelMinHeight, proposed))
                        }
                        .onEnded { _ in
                            dragStartHeight = nil
                        }
                )
                } // end if showActionsPanel (drag handle)
                // Visual separator with label between results and actions
                HStack(spacing: 8) {
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(.blue.opacity(0.35))
                    Image(systemName: "bolt.fill")
                        .foregroundColor(.blue)
                        .font(.caption)
                    Text("BULK ACTIONS")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.blue)
                        .kerning(1.2)
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(.blue.opacity(0.35))
                }
                .padding(.horizontal)
                .padding(.top, 6)
            actionsPanelBody
        } // end actions panel
    }

    @ViewBuilder
    private var actionsPanelBody: some View {
                VStack(alignment: .leading, spacing: 0) {
                    // ── Header row ───────────────────────────────────────────
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.blue)
                        Text("\(selectedPoliciesForActions.compactMap { $0 }.count) policies selected")
                            .font(.subheadline)
                            .fontWeight(.semibold)

                        Spacer()

                        Button(action: { selectedPoliciesForActions.removeAll() }) {
                            Label("Clear", systemImage: "xmark.circle")
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)

                        Button(action: { showActionsPanel.toggle() }) {
                            Label(showActionsPanel ? "Hide" : "Show",
                                  systemImage: showActionsPanel ? "chevron.down" : "chevron.up")
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

        if showActionsPanel {
                    Divider()
                        .padding(.horizontal, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {

                        // ── Tab picker ───────────────────────────────────────
                        HStack {
                            Picker("Action Tab", selection: $selectedActionsTab) {
                                Label("Tools", systemImage: "wrench.and.screwdriver")
                                    .tag(0)
                                Label("Icons", systemImage: "photo")
                                    .tag(1)
                                Label("Category", systemImage: "folder")
                                    .tag(2)
                                Label("Destructive", systemImage: "exclamationmark.triangle.fill")
                                    .tag(3)
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 520)
                            Spacer()
                        }
                        .padding(.bottom, 8)

                    Group {
                        switch selectedActionsTab {
                        case 0:
                            toolsTabContent
                        case 1:
                            iconsTabContent
                        case 2:
                            categoryTabContent
                        case 3:
                            destructiveTabContent
                        default:
                            EmptyView()
                        }
                    }
                    }
                    .padding(.horizontal, 4)
                    .padding(.bottom, 8)
                    } // end ScrollView
                } // end if showActionsPanel
                } // end inner VStack
                .frame(height: showActionsPanel ? effectiveActionsPanelHeight : nil)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.blue.opacity(0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.blue.opacity(0.25), lineWidth: 1)
                        )
                )
                .padding(.horizontal)
                .padding(.bottom, 8)
    }

    // -- Tools tab -----------------------------------------------------
    @ViewBuilder
    private var toolsTabContent: some View {
        VStack(alignment: .leading, spacing: 0) {
                                        // ── Open in Browser ───────────────────────
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack(spacing: 6) {
                                                Image(systemName: "safari")
                                                    .foregroundColor(.green)
                                                Text("Open in Browser")
                                                    .font(.headline)
                                            }
                                            Text("Opens each selected policy in the Jamf Pro web interface. Each policy opens in a new browser tab.")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                            Button {
                                                openSelectedPoliciesInBrowser()
                                            } label: {
                                                Label(
                                                    "Open \(selectedPoliciesForActions.compactMap { $0 }.count) Policies in Browser",
                                                    systemImage: "safari"
                                                )
                                            }
                                            .buttonStyle(.borderedProminent)
                                            .tint(.green)
                                            .disabled(selectedPoliciesForActions.isEmpty)
                                        }
                                        .padding(.horizontal)
                                        .padding(.top, 12)

                                        Divider()
                                            .padding(.horizontal)
                                            .padding(.vertical, 8)
            exportPoliciesSection

                                        Divider()
                                            .padding(.horizontal)
                                            .padding(.vertical, 8)
            xmlFindReplaceSection

                                        Divider()
                                            .padding(.horizontal)
                                            .padding(.vertical, 8)
            replacePoliciesSection
        }
    }

    // -- Export (XML or JSON) -------------------------------------------
    @ViewBuilder
    private var exportPoliciesSection: some View {
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack(spacing: 6) {
                                                Image(systemName: "arrow.down.doc.fill")
                                                    .foregroundColor(.orange)
                                                Text("Export Policies")
                                                    .font(.headline)
                                            }
                                            Text("Downloads each selected policy as an individual \(exportFormat.displayName) file into a new folder (named after the search string plus a timestamp) in your Downloads folder.")
                                                .font(.caption)
                                                .foregroundColor(.secondary)

                                            // Format toggle: XML or JSON
                                            Picker("Format", selection: $exportFormat) {
                                                ForEach(PolicyExportFormat.allCases) { fmt in
                                                    Text(fmt.displayName).tag(fmt)
                                                }
                                            }
                                            .pickerStyle(.segmented)
                                            .frame(maxWidth: 220)

            HStack(spacing: 12) {
                Button {
                    exportSelectedPolicies()
                } label: {
                                                    Label("Export \(selectedPoliciesForActions.compactMap { $0 }.count) Policies as \(exportFormat.displayName)",
                                                          systemImage: "arrow.down.doc")
                                                }
                                                .buttonStyle(.borderedProminent)
                                                .tint(.orange)
                                                .disabled(selectedPoliciesForActions.isEmpty)
                                            }
                                        }
                                        .padding(.horizontal)

    }

    // MARK: - Export action (extracted from the button closure to help the type-checker)
    private func exportSelectedPolicies() {
                                                    let ids = selectedPoliciesForActions.compactMap { $0 }
                                                    guard !ids.isEmpty else { return }
                                                    let chosenFormat = exportFormat
                                                    let total = ids.count
                                                    let exportFolderName = makeExportFolderName()
                                                    progress.showProgress()

                                                    // Track completions so a single "Download Complete"
                                                    // notification is shown after ALL downloads finish
                                                    // (per-file alerts are suppressed via notifyOnCompletion: false).
                                                    // These locals are mutated only on the main queue below.
                                                    var completedCount = 0
                                                    var savedPaths: [String] = []

                                                    for pid in ids {
                                                        ASyncFileDownloader.downloadFileAsyncAuth(
                                                            objectID: pid,
                                                            resourceType: .policies,
                                                            server: server,
                                                            authToken: networkController.authToken,
                                                            format: chosenFormat,
                                                            notifyOnCompletion: false,
                                                            subfolder: exportFolderName
                                                        ) { path, error in
                                                            if let path {
                                                                print("Exported policy \(pid) to: \(path)")
                                                            } else if let error {
                                                                print("Export failed for policy \(pid): \(error)")
                                                                DispatchQueue.main.async {
                                                                    networkController.messageStore?.show(
                                                                        "\(chosenFormat.displayName) export failed for policy \(pid)",
                                                                        level: .error,
                                                                        details: error.localizedDescription
                                                                    )
                                                                }
                                                            }
                                                            // Tally on the main queue; fire the single
                                                            // completion notification once everything is done.
                                                            DispatchQueue.main.async {
                                                                completedCount += 1
                                                                if let path { savedPaths.append(path) }
                                                                if completedCount == total {
                                                                    progress.waitForABit()
                                                                    ASyncFileDownloader.showBatchDownloadCompletedNotification(savedPaths: savedPaths)
                                                                    networkController.messageStore?.show(
                                                                        "\(chosenFormat.displayName) export complete",
                                                                        level: .success,
                                                                        details: "\(savedPaths.count) of \(total) policies saved to Downloads/\(exportFolderName)"
                                                                    )
                                                                }
                                                            }
                                                        }
                                                    }

                                                    networkController.messageStore?.show(
                                                        "\(chosenFormat.displayName) export started",
                                                        level: .info,
                                                        details: "Exporting \(total) policies to Downloads/\(exportFolderName)"
                                                    )
    }

    /// Builds the export folder name: "<search string>_<yyyy-MM-dd_HH-mm-ss>".
    /// Characters not valid in file names are replaced; falls back to "Policies" when the search is empty.
    private func makeExportFolderName() -> String {
        let trimmed = searchString.trimmingCharacters(in: .whitespacesAndNewlines)
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines).union(.controlCharacters)
        var base = trimmed.components(separatedBy: invalid).joined(separator: "_")
        // Avoid hidden folders / relative path components
        while base.hasPrefix(".") { base.removeFirst() }
        if base.isEmpty { base = "Policies" }
        if base.count > 100 { base = String(base.prefix(100)) }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return "\(base)_\(formatter.string(from: Date()))"
    }
    
    // -- Find & Replace in XML---------------------------------------------
    @ViewBuilder
    private var xmlFindReplaceSection: some View {
                                        // ── XML Find & Replace ────────────────────
                                        VStack(alignment: .leading, spacing: 10) {
                                            HStack(spacing: 6) {
                                                Image(systemName: "text.magnifyingglass")
                                                    .foregroundColor(.teal)
                                                Text("Find & Replace in XML")
                                                    .font(.headline)
                                            }
                                            Text("Select XML files or a folder, preview matches, then apply the replacement.")
                                                .font(.caption)
                                                .foregroundColor(.secondary)

                                            // ── Search / Replacement fields ───────
                                            Grid(alignment: .leadingFirstTextBaseline,
                                                 horizontalSpacing: 8,
                                                 verticalSpacing: 6) {
                                                GridRow {
                                                    Text("Find:")
                                                        .font(.subheadline)
                                                        .gridColumnAlignment(.trailing)
                                                    OutlinedTextField("Search string…", text: $xmlFRSearch,
                                                                      strokeColor: .teal)
                                                        .frame(maxWidth: 340)
                                                }
                                                GridRow {
                                                    Text("Replace:")
                                                        .font(.subheadline)
                                                        .gridColumnAlignment(.trailing)
                                                    OutlinedTextField("Replacement string…", text: $xmlFRReplacement,
                                                                      strokeColor: .teal)
                                                        .frame(maxWidth: 340)
                                                }
                                            }

                                            // ── File selection ────────────────────
                                            HStack(spacing: 10) {
                                                Button {
                                                    Task { @MainActor in
                                                        policyBrain.showOpenPanelForXMLFindReplace()
                                                        xmlFRShowPreview = false
                                                        xmlFRShowResults = false
                                                    }
                                                } label: {
                                                    Label("Select Files / Folder…",
                                                          systemImage: "folder.badge.plus")
                                                }
                                                .buttonStyle(.bordered)
                                                .tint(.teal)

                                                if !policyBrain.xmlFindReplaceFiles.isEmpty {
                                                    Text("\(policyBrain.xmlFindReplaceFiles.count) file(s) selected")
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)

                                                    Button {
                                                        policyBrain.xmlFindReplaceFiles = []
                                                        policyBrain.xmlFindReplacePreviewResults = []
                                                        policyBrain.xmlFindReplaceApplyResults = []
                                                        policyBrain.xmlFindReplaceApplied = false
                                                        xmlFRShowPreview = false
                                                        xmlFRShowResults = false
                                                    } label: {
                                                        Image(systemName: "xmark.circle.fill")
                                                            .foregroundColor(.secondary)
                                                    }
                                                    .buttonStyle(.plain)
                                                    .help("Clear file selection")
                                                }
                                            }

                                            // File list (collapsed to 3 rows max)
                                            if !policyBrain.xmlFindReplaceFiles.isEmpty {
                                                DisclosureGroup("Show selected files (\(policyBrain.xmlFindReplaceFiles.count))") {
                                                    ScrollView {
                                                        VStack(alignment: .leading, spacing: 2) {
                                                            ForEach(policyBrain.xmlFindReplaceFiles, id: \.path) { url in
                                                                Text(url.lastPathComponent)
                                                                    .font(.caption2)
                                                                    .foregroundColor(.secondary)
                                                            }
                                                        }
                                                        .padding(.leading, 4)
                                                    }
                                                    .frame(maxHeight: 100)
                                                }
                                                .font(.caption)
                                            }

                                            // ── Action buttons ────────────────────
                                            HStack(spacing: 10) {
                                                Button {
                                                    guard !xmlFRSearch.isEmpty,
                                                          !policyBrain.xmlFindReplaceFiles.isEmpty else { return }
                                                    xmlFRShowPreview = true
                                                    xmlFRShowResults = false
                                                    policyBrain.previewXMLFindReplace(
                                                        search: xmlFRSearch,
                                                        replacement: xmlFRReplacement
                                                    )
                                                } label: {
                                                    Label("Preview Changes", systemImage: "eye")
                                                }
                                                .buttonStyle(.bordered)
                                                .tint(.teal)
                                                .disabled(xmlFRSearch.isEmpty ||
                                                          policyBrain.xmlFindReplaceFiles.isEmpty ||
                                                          policyBrain.xmlFindReplaceInProgress)

                                                Button {
                                                    guard !xmlFRSearch.isEmpty,
                                                          !policyBrain.xmlFindReplaceFiles.isEmpty else { return }
                                                    xmlFRShowResults = true
                                                    xmlFRShowPreview = false
                                                    policyBrain.applyXMLFindReplace(
                                                        search: xmlFRSearch,
                                                        replacement: xmlFRReplacement
                                                    )
                                                } label: {
                                                    Label("Apply Changes", systemImage: "pencil.and.list.clipboard")
                                                }
                                                .buttonStyle(.borderedProminent)
                                                .tint(.teal)
                                                .disabled(xmlFRSearch.isEmpty ||
                                                          policyBrain.xmlFindReplaceFiles.isEmpty ||
                                                          policyBrain.xmlFindReplaceInProgress)

                                                if policyBrain.xmlFindReplaceInProgress {
                                                    ProgressView().scaleEffect(0.75)
                                                }
                                            }

                                            // ── Preview results ───────────────────
                                            if xmlFRShowPreview && !policyBrain.xmlFindReplacePreviewResults.isEmpty {
                                                VStack(alignment: .leading, spacing: 0) {
                                                    Text("Preview — \(policyBrain.xmlFindReplacePreviewResults.filter { $0.matchCount > 0 }.count) file(s) with matches")
                                                        .font(.caption)
                                                        .fontWeight(.semibold)
                                                        .padding(.bottom, 4)

                                                    ScrollView {
                                                        VStack(alignment: .leading, spacing: 6) {
                                                            ForEach(policyBrain.xmlFindReplacePreviewResults) { p in
                                                                VStack(alignment: .leading, spacing: 2) {
                                                                    HStack(spacing: 4) {
                                                                        Image(systemName: p.matchCount > 0
                                                                              ? "magnifyingglass.circle.fill"
                                                                              : "circle")
                                                                            .foregroundColor(p.matchCount > 0 ? .teal : .secondary)
                                                                            .font(.caption)
                                                                        Text("\(p.filename) — \(p.matchCount) match(es)")
                                                                            .font(.caption)
                                                                            .fontWeight(p.matchCount > 0 ? .semibold : .regular)
                                                                    }
                                                                    if p.matchCount > 0 {
                                                                        Text(p.snippet)
                                                                            .font(.caption2)
                                                                            .foregroundColor(.secondary)
                                                                            .lineLimit(2)
                                                                            .padding(.leading, 18)
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                    .frame(maxHeight: 160)
                                                }
                                                .padding(8)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 8)
                                                        .fill(Color.teal.opacity(0.06))
                                                        .overlay(RoundedRectangle(cornerRadius: 8)
                                                            .stroke(Color.teal.opacity(0.2), lineWidth: 1))
                                                )
                                            }

                                            // ── Apply results ─────────────────────
                                            if xmlFRShowResults && !policyBrain.xmlFindReplaceApplyResults.isEmpty {
                                                VStack(alignment: .leading, spacing: 0) {
                                                    Text("Apply results")
                                                        .font(.caption)
                                                        .fontWeight(.semibold)
                                                        .padding(.bottom, 4)

                                                    ScrollView {
                                                        VStack(alignment: .leading, spacing: 4) {
                                                            ForEach(policyBrain.xmlFindReplaceApplyResults) { r in
                                                                HStack(spacing: 6) {
                                                                    Image(systemName: r.success
                                                                          ? (r.replacementsApplied > 0 ? "checkmark.circle.fill" : "minus.circle")
                                                                          : "xmark.circle.fill")
                                                                        .foregroundColor(r.success
                                                                                         ? (r.replacementsApplied > 0 ? .green : .secondary)
                                                                                         : .red)
                                                                        .font(.caption)
                                                                    Text(r.message)
                                                                        .font(.caption)
                                                                        .foregroundColor(r.success ? .primary : .red)
                                                                }
                                                            }
                                                        }
                                                    }
                                                    .frame(maxHeight: 120)
                                                }
                                                .padding(8)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 8)
                                                        .fill(Color.secondary.opacity(0.06))
                                                )
                                            }
                                        }
                                        .padding(.horizontal)
                                        .padding(.bottom, 12)
    }

    // -- Category tab -----------------------------------------------------
    @ViewBuilder
    private var categoryTabContent: some View {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Category")
                                        .font(.headline)
                                    Text("Selected: \(selectedPoliciesForActions.compactMap { $0 }.count) policies")
                                        .font(.subheadline).foregroundColor(.secondary)

                                    // Build a fast lookup table for categories so batch
                                    // actions avoid repeated `.first(where:)` scans.
                                    let categoriesById = Dictionary(uniqueKeysWithValues: networkController.categories.map { ($0.jamfId, $0) })

                                    // All category controls on one line
                                    HStack(spacing: 10) {
                                        Picker("Category:", selection: $selectedCategoryId) {
                                            Text("No category selected").tag(nil as Int?)
                                            ForEach(networkController.categories, id: \.self) { cat in
                                                Text(cat.name).tag(cat.jamfId as Int?)
                                            }
                                        }
                                        .frame(maxWidth: 280)
                                        .onAppear {
                                            if selectedCategoryId == nil {
                                                selectedCategoryId = networkController.categories.first?.jamfId
                                            }
                                        }
                                        .onChange(of: networkController.categories) { newCats in
                                            if selectedCategoryId == nil, let first = newCats.first {
                                                selectedCategoryId = first.jamfId
                                            }
                                        }

                                         Button("Update Category") {
                                            guard let catId = selectedCategoryId,
                                                  let cat = categoriesById[catId]
                                            else { return }
                                            progress.showProgress()
                                            progress.waitForABit()
                                            networkController.processBatchUpdateCategory(
                                                selection: Array(selectedPoliciesForActions),
                                                server: server,
                                                resourceType: .policyDetail,
                                                authToken: networkController.authToken,
                                                newCategoryName: cat.name,
                                                newCategoryID: String(catId)
                                            )
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.blue)
                                        .disabled(selectedCategoryId == nil)

                                        Divider()
                                            .frame(height: 22)

                                        Toggle("", isOn: $enableDisable)
                                            .toggleStyle(SwitchToggleStyle(tint: .red))
                                            .labelsHidden()
                                        Text(enableDisable ? "Enabled" : "Disabled")
                                            .foregroundColor(enableDisable ? .green : .red)
                                            .font(.subheadline)

                                         Button("Update Category / Enable") {
                                            guard let catId = selectedCategoryId,
                                                  let cat = categoriesById[catId]
                                            else { return }
                                            progress.showProgressView = true
                                            networkController.processingComplete = false
                                            progress.waitForABit()
                                            networkController.selectedCategory = cat
                                            networkController.processUpdatePoliciesCombined(
                                                selection: Array(selectedPoliciesForActions),
                                                server: server,
                                                resourceType: .policies,
                                                enableDisable: enableDisable,
                                                authToken: networkController.authToken
                                            )
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.blue)
                                        .disabled(selectedCategoryId == nil)

                                        Spacer()
                                    }
                                    Spacer()
                                }
                                .padding()
    }

    // -- Upload Replacement Policies from XML Files -------------------------------
    @ViewBuilder
    private var replacePoliciesSection: some View {
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack(spacing: 6) {
                                                Image(systemName: "arrow.up.doc.fill")
                                                    .foregroundColor(.purple)
                                                Text("Upload Replacement Policies")
                                                    .font(.subheadline)
                                                    .fontWeight(.semibold)
                                            }
                                            Text("Select one or more XML files. These can be uploaded to replace the policy whose ID matches the filename (e.g. 12345.xml → policy 12345)")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                            HStack(spacing: 12) {
                                                Button {
                                                    Task { @MainActor in
                                                        let files = policyBrain.showOpenPanelForXMLFiles()
                                                        guard !files.isEmpty else { return }
                                                        shouldAutoRefreshAfterReplaceUpload = true
                                                        progress.showProgress()
                                                        policyBrain.replacePolicies(
                                                            from: files,
                                                            server: server,
                                                            authToken: networkController.authToken
                                                        )
                                                        progress.waitForABit()
                                                    }
                                                } label: {
                                                    Label("Upload Replacements…", systemImage: "arrow.up.doc")
                                                }
                                                .buttonStyle(.borderedProminent)
                                                .tint(.purple)
                                                .disabled(policyBrain.replacePoliciesInProgress)

                                                if policyBrain.replacePoliciesInProgress {
                                                    ProgressView().scaleEffect(0.75)
                                                    Text("Replacing…")
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                }
                                            }

                                            // Per-file result summary
                                            if !policyBrain.replacePoliciesResults.isEmpty {
                                                VStack(alignment: .leading, spacing: 4) {
                                                    ForEach(policyBrain.replacePoliciesResults) { result in
                                                        HStack(spacing: 6) {
                                                            Image(systemName: result.success
                                                                  ? "checkmark.circle.fill"
                                                                  : "xmark.circle.fill")
                                                                .foregroundColor(result.success ? .green : .red)
                                                                .font(.caption)
                                                            Text(result.message)
                                                                .font(.caption)
                                                                .foregroundColor(result.success ? .primary : .red)
                                                        }
                                                    }
                                                }
                                                .padding(8)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 8)
                                                        .fill(Color.secondary.opacity(0.08))
                                                )
                                            }
                                        }
                                        .padding(.horizontal)
                                        .padding(.bottom, 12)
    }

  

    // -- Icons tab --------------------------------------------------------
    @ViewBuilder
    private var iconsTabContent: some View {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Icons")
                                        .font(.headline)
                                    Text("Selected: \(selectedPoliciesForActions.compactMap { $0 }.count) policies")
                                        .font(.subheadline).foregroundColor(.secondary)

                                    // Filter + horizontal icon strip
                                    HStack {
                                        TextField("Filter icons…", text: $actionsIconFilter)
                                            .textFieldStyle(RoundedBorderTextFieldStyle())
                                            .frame(maxWidth: 200)

                                        ScrollView(.horizontal, showsIndicators: true) {
                                            HStack(spacing: 8) {
                                                ForEach(
                                                    networkController.allIconsDetailed.filter {
                                                        actionsIconFilter.isEmpty ? true :
                                                        $0.name.lowercased().contains(actionsIconFilter.lowercased())
                                                    }
                                                ) { icon in
                                                    AsyncImage(url: URL(string: icon.url)) { phase in
                                                        switch phase {
                                                        case .success(let img):
                                                            img.resizable().scaledToFill()
                                                        case .failure:
                                                            Image(systemName: "photo").resizable().scaledToFit()
                                                        default:
                                                            ProgressView()
                                                        }
                                                    }
                                                    .frame(width: 32, height: 32)
                                                    .clipShape(Circle())
                                                    .overlay(
                                                        Circle().stroke(
                                                            actionsSelectedIcon?.id == icon.id ? Color.blue : Color.clear,
                                                            lineWidth: 2
                                                        )
                                                    )
                                                    .onTapGesture {
                                                        actionsSelectedIcon = icon
                                                        actionsSelectedIconString = icon.name
                                                    }
                                                    .help(icon.name)
                                                }
                                            }
                                            .padding(.vertical, 4)
                                        }
                                    }
                                    .onAppear {
                                        if actionsSelectedIcon == nil, let first = networkController.allIconsDetailed.first {
                                            actionsSelectedIcon = first
                                            actionsSelectedIconString = first.name
                                        }
                                    }
                                    .onChange(of: networkController.allIconsDetailed) { icons in
                                        if actionsSelectedIcon == nil, let first = icons.first {
                                            actionsSelectedIcon = first
                                            actionsSelectedIconString = first.name
                                        }
                                    }

                                    // Selected icon name
                                    HStack {
                                        Text("Selected:")
                                            .font(.subheadline)
                                        TextField("Selected icon", text: $actionsSelectedIconString)
                                            .textFieldStyle(RoundedBorderTextFieldStyle())
                                            .frame(maxWidth: 260)
                                    }

                                    // Action buttons
                                    HStack(spacing: 12) {
                                        Button("Update Icon") {
                                            guard let icon = actionsSelectedIcon else { return }
                                            progress.showProgress()
                                            progress.waitForABit()
                                            xmlController.updateIconBatch(
                                                selectedPoliciesInt: Array(selectedPoliciesForActions),
                                                server: server,
                                                authToken: networkController.authToken,
                                                iconFilename: icon.name,
                                                iconID: String(icon.id),
                                                iconURI: icon.url
                                            )
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.blue)
                                        .disabled(actionsSelectedIcon == nil || selectedPoliciesForActions.isEmpty)

                                        Button("Refresh Icons") {
                                            progress.showProgress()
                                            progress.waitForABit()
                                            // Load icons efficiently from the detailed policies' icon URLs.
                                            Task {
                                                await networkController.refreshIconsFromPolicies(
                                                    server: server,
                                                    authToken: networkController.authToken
                                                )
                                            }
                                        }
                                        .buttonStyle(.bordered)
                                    }
                                    Spacer()
                                }
                                .padding()
    }

    // -- Destructive tab --------------------------------------------------
    private var destructiveTabContent: some View {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .foregroundColor(.red)
                                        Text("These actions are irreversible — confirm each prompt carefully.")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(.bottom, 4)
                                    PolicyDetailClearItemsTabView(
                                        server: server,
                                        selectedPoliciesInt: Array(selectedPoliciesForActions)
                                    )
                                }
    }

    // -- Raw Data match detail (snippet + single-policy download) --------
    // Shown under a policy row when the "Raw Data (Anywhere)" search scope
    // is active and that policy matched. Displays where the search string
    // occurs within the policy's full record and offers a quick way to
    // download just that policy for closer examination.
    @ViewBuilder
    private func rawMatchDetail(for policy: PolicyDetailed) -> some View {
        let snippets = rawDataSnippets(for: policy)
        if !snippets.isEmpty, let jamfId = policy.general?.jamfId {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(snippets.enumerated()), id: \.offset) { _, snippet in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "text.magnifyingglass")
                            .foregroundColor(.teal)
                            .font(.caption2)
                        Text(snippet)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                    }
                }
                Button {
                    downloadPolicyForInspection(jamfId: jamfId)
                } label: {
                    Label("Download Policy \(jamfId) (\(exportFormat.displayName)) for Inspection", systemImage: "arrow.down.doc")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .tint(.teal)
                .controlSize(.small)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.teal.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.teal.opacity(0.25), lineWidth: 1))
            )
            .padding(.leading, 36)
            .padding(.trailing, 8)
            .padding(.bottom, 6)
        }
    }

    
    // MARK: - Actions

    private func openSelectedPoliciesInBrowser() {
        let ids = selectedPoliciesForActions.compactMap { $0 }
        guard !ids.isEmpty else { return }
        // Build the Jamf Pro web UI URL directly: server/policies.html?id=<id>&o=r
        // (same pattern produced by translateJamfAPIURL for policy resources)
        for pid in ids {
            let webURL = "\(server)/policies.html?id=\(pid)&o=r"
            layout.openURL(urlString: webURL)
        }
    }

    // MARK: - Matching Logic

    /// Evaluates one line of search criteria (text + scope + field + mode + case + empty-field)
    /// against a policy. Shared by the primary search line and the optional second line.
    private func lineMatches(
        _ policy: PolicyDetailed,
        search: String,
        scope: TextSearchScope,
        field: SearchField,
        fieldIsEmpty: Bool,
        mode: MatchMode,
        caseSensitive isCaseSensitive: Bool
    ) -> Bool {
        // Evaluate empty-field filter (if requested)
        if fieldIsEmpty && !field.isFieldEmpty(in: policy) { return false }

        // Evaluate text search filter (if provided) according to the selected scope
        let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }

        // Helper to match a single text value according to options
        func matchText(_ value: String?) -> Bool {
            guard let value = value else { return false }
            let lhs = isCaseSensitive ? value : value.lowercased()
            let rhs = isCaseSensitive ? trimmed : trimmed.lowercased()
            switch mode {
            case .contains: return lhs.contains(rhs)
            case .startsWith: return lhs.hasPrefix(rhs)
            }
        }

        switch scope {
        case .title:
            return matchText(policy.general?.name)
        case .all:
            return SearchField.all.isMatch(in: policy, search: trimmed, matchMode: mode, caseSensitive: isCaseSensitive)
        case .selectedField:
            return field.isMatch(in: policy, search: trimmed, matchMode: mode, caseSensitive: isCaseSensitive)
        case .rawData:
            // Search the full JSON serialization of the decoded policy using the pre-built cache.
            guard let jamfId = policy.general?.jamfId,
                  let raw = rawDataCache[jamfId] else { return false }
            let options: String.CompareOptions = isCaseSensitive ? [] : [.caseInsensitive]
            switch mode {
            case .contains:
                return raw.range(of: trimmed, options: options) != nil
            case .startsWith:
                return raw.range(of: trimmed, options: options.union([.anchored])) != nil
            }
        }
    }

    /// True when the second search line is enabled and actually has criteria to apply.
    private var secondLineIsActive: Bool {
        secondLineEnabled && (!secondSearchString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || secondSelectedFieldIsEmpty)
    }

    func isPolicyMatch(_ policy: PolicyDetailed) -> Bool {
        // Primary (first line) criteria
        let firstLineMatches = lineMatches(
            policy,
            search: searchString,
            scope: textSearchScope,
            field: selectedFieldForFilter,
            fieldIsEmpty: selectedFieldIsEmpty,
            mode: matchMode,
            caseSensitive: caseSensitive
        )

        // Optional second line — ignored unless enabled via its toggle (AND-combined with the first line)
        let secondLineMatchesResult: Bool = {
            guard secondLineEnabled else { return true }
            return lineMatches(
                policy,
                search: secondSearchString,
                scope: secondTextSearchScope,
                field: secondSelectedFieldForFilter,
                fieldIsEmpty: secondSelectedFieldIsEmpty,
                mode: secondMatchMode,
                caseSensitive: secondCaseSensitive
            )
        }()
        
        // Evaluate trigger filters (if any are enabled)
        let triggerFiltersMatch: Bool = {
            // If none enabled, ignore
            if !filterTriggerCheckinEnabled && !filterTriggerEnrollmentCompleteEnabled && !filterTriggerLoginEnabled && !filterTriggerNetworkStateChangedEnabled && !filterTriggerStartupEnabled {
                return true
            }
            if filterTriggerCheckinEnabled {
                if (policy.general?.triggerCheckin ?? false) != filterTriggerCheckinValue { return false }
            }
            if filterTriggerEnrollmentCompleteEnabled {
                if (policy.general?.triggerEnrollmentComplete ?? false) != filterTriggerEnrollmentCompleteValue { return false }
            }
            if filterTriggerLoginEnabled {
                if (policy.general?.triggerLogin ?? false) != filterTriggerLoginValue { return false }
            }
            if filterTriggerNetworkStateChangedEnabled {
                if (policy.general?.triggerNetworkStateChanged ?? false) != filterTriggerNetworkStateChangedValue { return false }
            }
            if filterTriggerStartupEnabled {
                if (policy.general?.triggerStartup ?? false) != filterTriggerStartupValue { return false }
            }
            return true
        }()

        return firstLineMatches && secondLineMatchesResult && triggerFiltersMatch
    }
}

// Search fields and logic for matching
enum SearchField: String, CaseIterable {
    case all
    case generalName
    case generalID
    case generalEnabled
    case customTrigger
    case selfServiceDisplayName
    case selfServiceDescription
    case selfServiceIconURI
    case packages
    case scripts
    case scriptParameters

    // New scope-related fields
    case scopeAllComputers
    case scopeAllJSSUsers
    case scopeComputers
    case scopeComputerGroups
    case scopeBuildings
    case scopeDepartments
    case scopeLimitToUsers
    case scopeLimitationsUsers
    case scopeExclusions

    var displayName: String {
        switch self {
        case .all: return "All"
        case .generalName: return "General: Name"
        case .generalID: return "General: ID"
        case .generalEnabled: return "General: Enabled"
        case .customTrigger: return "General: Custom Trigger"
        case .selfServiceDisplayName: return "Self Service: Display Name"
        case .selfServiceDescription: return "Self Service: Description"
        case .selfServiceIconURI: return "Self Service: Icon URI"
        case .packages: return "Packages"
        case .scripts: return "Scripts"
        case .scriptParameters: return "Script Parameters"
        case .scopeAllComputers: return "Scope: All Computers"
        case .scopeAllJSSUsers: return "Scope: All JSS Users"
        case .scopeComputers: return "Scope: Computers"
        case .scopeComputerGroups: return "Scope: Computer Groups"
        case .scopeBuildings: return "Scope: Buildings"
        case .scopeDepartments: return "Scope: Departments"
        case .scopeLimitToUsers: return "Scope: Limit To Users"
        case .scopeLimitationsUsers: return "Scope: Limitations: Users"
        case .scopeExclusions: return "Scope: Exclusions"
        }
    }

    func isMatch(in policy: PolicyDetailed, search: String, matchMode: PolicySearchView.MatchMode = .contains, caseSensitive: Bool = false) -> Bool {
        // Normalize inputs depending on case sensitivity
        let targetSearch = caseSensitive ? search : search.lowercased()
        func match(_ value: String?) -> Bool {
            guard let v = value else { return false }
            let subject = caseSensitive ? v : v.lowercased()
            switch matchMode {
            case .contains:
                return subject.contains(targetSearch)
            case .startsWith:
                return subject.hasPrefix(targetSearch)
            }
        }

        // Returns true if any parameter (4–11) of a script matches
        func matchScriptParameters(_ script: PolicyScripts) -> Bool {
            return match(script.parameter4)  ||
                   match(script.parameter5)  ||
                   match(script.parameter6)  ||
                   match(script.parameter7)  ||
                   match(script.parameter8)  ||
                   match(script.parameter9)  ||
                   match(script.parameter10) ||
                   match(script.parameter11)
        }

        switch self {
        case .all:
            // include general, self-service, packages, scripts and scope related fields
            return
                match(policy.general?.name) ||
                (policy.general?.jamfId != nil && {
                    let idString = String(describing: policy.general!.jamfId!)
                    let subject = caseSensitive ? idString : idString.lowercased()
                    switch matchMode {
                    case .contains: return subject.contains(targetSearch)
                    case .startsWith: return subject.hasPrefix(targetSearch)
                    }
                }()) ||
                (policy.general?.enabled != nil && {
                    let enabledString = String(describing: policy.general!.enabled!)
                    let subject = caseSensitive ? enabledString : enabledString.lowercased()
                    switch matchMode {
                    case .contains: return subject.contains(targetSearch)
                    case .startsWith: return subject.hasPrefix(targetSearch)
                    }
                }()) ||
                match(policy.general?.triggerOther) ||
                match(policy.self_service?.selfServiceDisplayName) ||
                match(policy.self_service?.selfServiceDescription) ||
                match(policy.self_service?.selfServiceIcon?.uri) ||
                // packages: match any package name or package id
                (policy.package_configuration?.packages.contains { pkg in
                    // match name
                    if match(pkg.name) { return true }
                    // match ID as string
                    let idString = String(describing: pkg.jamfId)
                    let subject = caseSensitive ? idString : idString.lowercased()
                    switch matchMode { case .contains: return subject.contains(targetSearch); case .startsWith: return subject.hasPrefix(targetSearch) }
                } ?? false) ||
                // scripts: match any script name or any of its parameters
                (policy.scripts?.contains { match($0.name) || matchScriptParameters($0) } ?? false) ||
                // scope checks: match basic boolean/string forms and any names inside scope arrays
                (policy.scope?.allComputers != nil && {
                    let subjectString = String(describing: policy.scope!.allComputers!)
                    let subject = caseSensitive ? subjectString : subjectString.lowercased()
                    switch matchMode { case .contains: return subject.contains(targetSearch); case .startsWith: return subject.hasPrefix(targetSearch) }
                }()) ||
                (policy.scope?.all_jss_users != nil && {
                    let subjectString = String(describing: policy.scope!.all_jss_users!)
                    let subject = caseSensitive ? subjectString : subjectString.lowercased()
                    switch matchMode { case .contains: return subject.contains(targetSearch); case .startsWith: return subject.hasPrefix(targetSearch) }
                }()) ||
                (policy.scope?.computers?.contains { match($0.name) } ?? false) ||
                (policy.scope?.computerGroups?.contains { match($0.name ?? "") } ?? false) ||
                (policy.scope?.buildings?.contains { match($0.name) } ?? false) ||
                (policy.scope?.departments?.contains { match($0.name) } ?? false) ||
                (policy.scope?.limitToUsers?.users?.contains { match($0.name) } ?? false) ||
                (policy.scope?.limitations?.users?.contains { match($0.name) } ?? false) ||
                // exclusions: check common exclusion arrays for matching names
                (policy.scope?.exclusions?.computers?.contains { match($0.name) } ?? false) ||
                (policy.scope?.exclusions?.computerGroups?.contains { match($0.name) } ?? false) ||
                (policy.scope?.exclusions?.buildings?.contains { match($0.name) } ?? false) ||
                (policy.scope?.exclusions?.departments?.contains { match($0.name) } ?? false) ||
                (policy.scope?.exclusions?.users?.contains { match($0.name) } ?? false)

        case .packages:
            return policy.package_configuration?.packages.contains { pkg in
                 if match(pkg.name) { return true }
                 let idString = String(describing: pkg.jamfId)
                 let subject = caseSensitive ? idString : idString.lowercased()
                 switch matchMode { case .contains: return subject.contains(targetSearch); case .startsWith: return subject.hasPrefix(targetSearch) }
            } ?? false

        case .scripts:
            // Match on script name OR any of its parameters
            return policy.scripts?.contains { match($0.name) || matchScriptParameters($0) } ?? false

        case .scriptParameters:
            // Match only against parameter values (4–11) across all scripts in the policy
            return policy.scripts?.contains { matchScriptParameters($0) } ?? false

        case .generalName:
            return match(policy.general?.name)
        case .generalID:
            if let id = policy.general?.jamfId { let idString = String(describing: id); return caseSensitive ? idString.contains(search) : idString.lowercased().contains(targetSearch) }
            return false
        case .generalEnabled:
            if let enabled = policy.general?.enabled { let enabledString = String(describing: enabled); return caseSensitive ? enabledString.contains(search) : enabledString.lowercased().contains(targetSearch) }
            return false
        case .customTrigger:
            return match(policy.general?.triggerOther)
        case .selfServiceDisplayName:
            return match(policy.self_service?.selfServiceDisplayName)
        case .selfServiceDescription:
            return match(policy.self_service?.selfServiceDescription)
        case .selfServiceIconURI:
            return match(policy.self_service?.selfServiceIcon?.uri)

        // Scope-specific cases
        case .scopeAllComputers:
            if let val = policy.scope?.allComputers { let stringValue = String(describing: val); let subject = caseSensitive ? stringValue : stringValue.lowercased(); switch matchMode { case .contains: return subject.contains(targetSearch); case .startsWith: return subject.hasPrefix(targetSearch) } }
            return false
        case .scopeAllJSSUsers:
            if let val = policy.scope?.all_jss_users { let stringValue = String(describing: val); let subject = caseSensitive ? stringValue : stringValue.lowercased(); switch matchMode { case .contains: return subject.contains(targetSearch); case .startsWith: return subject.hasPrefix(targetSearch) } }
            return false
        case .scopeComputers:
            return policy.scope?.computers?.contains { match($0.name) } ?? false
        case .scopeComputerGroups:
            return policy.scope?.computerGroups?.contains { match($0.name ?? "") } ?? false
        case .scopeBuildings:
            return policy.scope?.buildings?.contains { match($0.name) } ?? false
        case .scopeDepartments:
            return policy.scope?.departments?.contains { match($0.name) } ?? false
        case .scopeLimitToUsers:
            return policy.scope?.limitToUsers?.users?.contains { match($0.name) } ?? false
        case .scopeLimitationsUsers:
            return policy.scope?.limitations?.users?.contains { match($0.name) } ?? false
        case .scopeExclusions:
            return (
                (policy.scope?.exclusions?.computers?.contains { match($0.name) } ?? false) ||
                (policy.scope?.exclusions?.computerGroups?.contains { match($0.name) } ?? false) ||
                (policy.scope?.exclusions?.buildings?.contains { match($0.name) } ?? false) ||
                (policy.scope?.exclusions?.departments?.contains { match($0.name) } ?? false) ||
                (policy.scope?.exclusions?.users?.contains { match($0.name) } ?? false)
            )
        }
    }

    func isFieldEmpty(in policy: PolicyDetailed) -> Bool {
        switch self {
        case .all:
            return false
        case .generalName:
            return (policy.general?.name?.isEmpty ?? true)
        case .generalID:
            return policy.general?.jamfId == nil
        case .generalEnabled:
            return policy.general?.enabled == nil
        case .customTrigger:
            return (policy.general?.triggerOther?.isEmpty ?? true)
        case .selfServiceDisplayName:
            return (policy.self_service?.selfServiceDisplayName?.isEmpty ?? true)
        case .selfServiceDescription:
            return (policy.self_service?.selfServiceDescription?.isEmpty ?? true)
        case .selfServiceIconURI:
            return (policy.self_service?.selfServiceIcon?.uri ?? "").isEmpty
        case .packages:
            return (policy.package_configuration?.packages.isEmpty ?? true)
        case .scripts:
            return (policy.scripts?.isEmpty ?? true)
        case .scriptParameters:
            // Consider empty when no script has any non-empty parameter
            return !(policy.scripts?.contains { script in
                [script.parameter4, script.parameter5, script.parameter6,
                 script.parameter7, script.parameter8, script.parameter9,
                 script.parameter10, script.parameter11]
                    .contains { $0 != nil && !$0!.isEmpty }
            } ?? false)

        // Scope emptiness checks
        case .scopeAllComputers:
            return policy.scope?.allComputers == nil
        case .scopeAllJSSUsers:
            return policy.scope?.all_jss_users == nil
        case .scopeComputers:
            return (policy.scope?.computers?.isEmpty ?? true)
        case .scopeComputerGroups:
            return (policy.scope?.computerGroups?.isEmpty ?? true)
        case .scopeBuildings:
            return (policy.scope?.buildings?.isEmpty ?? true)
        case .scopeDepartments:
            return (policy.scope?.departments?.isEmpty ?? true)
        case .scopeLimitToUsers:
            return (policy.scope?.limitToUsers?.users?.isEmpty ?? true)
        case .scopeLimitationsUsers:
            return (policy.scope?.limitations?.users?.isEmpty ?? true)
        case .scopeExclusions:
            let ex = policy.scope?.exclusions
            let hasAny = (ex?.computers?.isEmpty == false) || (ex?.computerGroups?.isEmpty == false) || (ex?.buildings?.isEmpty == false) || (ex?.departments?.isEmpty == false) || (ex?.users?.isEmpty == false)
            return !hasAny
        }
    }
}
