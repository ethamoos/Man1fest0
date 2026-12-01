import SwiftUI


struct ScriptsView: View {

    @EnvironmentObject var networkController: NetBrain
    @EnvironmentObject var progress: Progress
    
    @State private var searchText = ""
    @State private var debouncedQuery = ""
    @StateObject private var searchDebouncer = Debouncer()
    // Use ID-based selection to remain stable across list refreshes
    @State var selection = Set<Int>()

    @State private var scriptsLoadError: String? = nil
//    var selectedResourceType: ResourceType

    var server: String

    @State var scripts: [ScriptClassic] = []
//    @State var scripts: [Script] = []

    var body: some View {

        VStack(alignment: .leading) {

            if networkController.scripts.count > 0 {
                
                NavigationView {
                    
                    // Bind selection to IDs (jamfId) and use id: \.jamfId to keep List content stable
                    List(searchResults, id: \.jamfId, selection: $selection) { script in
                        NavigationLink(destination: ScriptsDetailView(script: script, scriptID: script.jamfId, server: server)) {
                            
                            HStack {
                                Image(systemName: "applescript")
                                Text("\(script.name)").font(.system(size: 12.0)).foregroundColor(.blue)
                            }
#if os(macOS)
                            .navigationTitle("Scripts")
#endif
                            .foregroundColor(.blue)
                        }
                    }

#if os(macOS)
                        .frame(minWidth: 300, maxWidth: .infinity)
#endif

                    //              ################################################################################
                    //              Toolbar
                    //              ################################################################################
                    
                    .toolbar {
                        
                            Button(action: {
                                progress.showProgress()
                                progress.waitForABit()
                                print("Refresh")
                 Task { try? await networkController.getAllScripts() }
                            }) {
                                HStack(spacing: 10) {
                                    Image(systemName: "arrow.clockwise")
                                    Text("Refresh")
                                }
                            }
                    }
                    
                    //              ################################################################################
                    //              Toolbar - END
                    //              ################################################################################
                    
                    .searchable(text: $searchText)
                    .onChange(of: selection) { newSelection in
                        // Persist user's script context across navigation.
                        networkController.lastSelectedScriptJamfId = newSelection.first
                    }
                    .onAppear {
                        applyRememberedScriptSelection()
                    }
                    .onChange(of: networkController.scripts) { _ in
                        // Re-apply once async loads/refreshes complete.
                        applyRememberedScriptSelection()
                    }
                    .onChange(of: searchText) { newValue in
                        // debounce updates to the query used for filtering
                        searchDebouncer.debounce(interval: 0.35) {
                            Task {
                                await MainActor.run {
                                    self.debouncedQuery = newValue
                                }
                            }
                        }
                    }

                    Text("\(networkController.scripts.count) total scripts")
                }
                
                #if os(macOS)
                .navigationTitle("Scripts")
#endif
                .navigationViewStyle(DefaultNavigationViewStyle())
                
            } else {
                // If no scripts are present, show a helpful retry UI instead of only a spinner
                if let err = scriptsLoadError {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No scripts found")
                            .font(.headline)
                        Text("Error: \(err)")
                            .font(.subheadline)
                            .foregroundColor(.red)
                        HStack {
                            Button(action: {
                                scriptsLoadError = nil
                                progress.showProgress()
                                Task {
                                    do {
                                        try await networkController.getAllScripts()
                                        scriptsLoadError = nil
                                    } catch {
                                        scriptsLoadError = String(describing: error)
                                    }
                                    progress.endProgress()
                                }
                            }) {
                                Text("Retry")
                            }
                            .buttonStyle(.borderedProminent)

                            Button(action: {
                                // Open Scripts view's server URL in browser for debugging
                                if let url = URL(string: server) {
                                    NSWorkspace.shared.open(url)
                                }
                            }) {
                                Text("Open Server")
                            }
                        }
                    }
                    .padding()
                } else {
                    ProgressView {
                        Text("Loading")
                            .font(.title)
                    }
                }
            }
        }
        
        .frame(minWidth: 200, minHeight: 100, alignment: .leading)

        .onAppear {
            networkController.separationLine()
            print("ScriptsView appeared.")
            print(networkController.scripts.count)
            applyRememberedScriptSelection()
            
            if networkController.scripts.count == 0 {
                      print("Fetching scripts")
                Task {
                    do {
                        try await networkController.getAllScripts()
                        scriptsLoadError = nil
                    } catch {
                        scriptsLoadError = String(describing: error)
                        print("getAllScripts failed: \(error)")
                    }
                }
            }
        }
        
        if progress.showProgressView == true {
            
            ProgressView {
                
                Text("Processing")
                    .padding()
            }
        } else {
            Text("")
        }
    }
    
    var searchResults: [ScriptClassic] {
        let query = debouncedQuery.isEmpty ? searchText : debouncedQuery
        if query.isEmpty {
            return networkController.scripts
        } else {
            return networkController.scripts.filter { $0.name.lowercased().contains(query.lowercased())}
        }
    }

    private func applyRememberedScriptSelection() {
        guard let remembered = networkController.lastSelectedScriptJamfId else { return }
        guard networkController.scripts.contains(where: { $0.jamfId == remembered }) else { return }
        if selection != [remembered] {
            selection = [remembered]
        }
    }
}
