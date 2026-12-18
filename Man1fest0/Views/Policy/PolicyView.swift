import Foundation
import SwiftUI

struct HorizontalProgressViewStyle: ProgressViewStyle {
    
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            ProgressView()
                .progressViewStyle(.circular)
            configuration.label
        }.foregroundColor(.secondary)
    }
}

extension ProgressViewStyle where Self == HorizontalProgressViewStyle {
    static var horizontal: HorizontalProgressViewStyle { .init() }
}



struct PolicyView: View {
    
    var server: String
    var selectedResourceType: ResourceType
    
    //  ########################################################################################
    //  ENVIRONMENT
    //  ########################################################################################
    
    @EnvironmentObject var progress: Progress
    
    @EnvironmentObject var layout: Layout
    
    @EnvironmentObject var networkController: NetBrain
    
    @EnvironmentObject var xmlController: XmlBrain
    
    @EnvironmentObject var scopingController: ScopingBrain
    
    //    ########################################################################################
    //    SELECTIONS
    //    ########################################################################################
    
    // ID-based selection survives list refreshes and supports restore when returning to this view.
    @State private var selection = Set<Int>()
    
    @State var searchText = ""
    // Focus state for the search field, used so Cmd-F can jump straight to search.
    @FocusState private var searchFieldFocused: Bool
    
    var body: some View {
        
        VStack(alignment: .leading) {
            
            if networkController.resourceAccess == false {
                Text("Loading...... please wait")
                    
            } else {
                
                if networkController.policies.count > 0 {
                    NavigationView {
                        
#if os(macOS)
                        List(searchResults, selection: $selection) { policy in
                            NavigationLink(destination: PolicyDetailView(server: server, policy: policy, policyID: policy.jamfId ?? 1)) {
                                
                                HStack {
                                    Image(systemName:"text.justify")
                                    Text("\(policy.name)")
                                }
#if os(macOS)
                                .navigationTitle("JamfPolicy")
#endif
                                .foregroundColor(.blue)
                            }
                            .tag(policy.jamfId ?? -1)
                        }
#if os(macOS)
                        .frame(minWidth: 300, maxWidth: .infinity)
#endif
                        .toolbar {
                            Button(action: {
                                progress.showProgress()
                                progress.waitForABit()
                                                                    print("Refreshing getAllPolicies")

                                // Use the two-argument variant which populates `self.policies`
                                // (the array this list reads) as well as `allPoliciesConverted`.
                                // This makes the list refresh visually without needing to
                                // navigate away and back.
                                Task { try await networkController.getAllPolicies(server: server, authToken: networkController.authToken) }
//                                                                }
//                                if selection.name.isEmpty == false {
//                                    print("Policy is selected")
//                                    print("Refreshing detailed policy:\(selection.jamfId ?? 0)")
//                                    Task {
//                                        try await networkController.getDetailedPolicy(server: server, authToken: networkController.authToken, policyID: String(describing: selection.jamfId ?? 0))
//                                    }
//                                    print("Refreshing getAllPolicies")
//                                    Task { try await networkController.getAllPolicies(server: server) }
//                                    print("Refresh getPolicyAsXML")
//                                    xmlController.getPolicyAsXML(server: server, policyID: Int(selection.jamfId ?? 0), authToken: networkController.authToken)
//                                } else {
//                                    print("Policy View - No Policy is selected")
//                                    print("Refreshing all policies")
//                                    Task { try await networkController.getAllPolicies(server: server) }
//                                }
                            }) {
                                HStack(spacing: 10) {
                                    Image(systemName: "arrow.clockwise")
                                    Text("Refresh")
                                }
                            }
                            .buttonStyle(.bordered)
                            .tint(.blue)
                            // Keyboard shortcut: Cmd-R refreshes the full policy list.
                            .keyboardShortcut("r", modifiers: [.command])
                            .help("Refresh (⌘R)")

                            // Hidden button so Cmd-F focuses the search field below,
                            // matching the pattern used in PoliciesActionView.
                            Button(action: { searchFieldFocused = true }) {
                                EmptyView()
                            }
                            .keyboardShortcut("f", modifiers: [.command])
                            .hidden()
                        }
                        .searchable(text: $searchText)
                        .searchFocusedCompat($searchFieldFocused)
                        .onChange(of: selection) { newSelection in
                            // Persist the user's last policy choice so it can be restored later.
                            networkController.lastSelectedPolicyJamfId = newSelection.first
                        }
                        .onAppear {
                            applyRememberedPolicySelection()
                        }
                        .onChange(of: networkController.policies) { _ in
                            // Re-apply once policy data is refreshed/loaded asynchronously.
                            applyRememberedPolicySelection()
                        }
                        
                        Text("\(networkController.policies.count) total policies")
                            .toolbar {
                            }
#else
//                        List(searchResults, id: \.self) { policy in
//                            NavigationLink(destination: PolicyDetailView_iOS(server: server, policy: policy, policyID: policy.jamfId ?? 1)) {
//                                HStack {
//                                    Image(systemName:"text.justify")
//                                    Text("\(policy.name)")
//                                }
//#if os(macOS)
//                                .navigationTitle("JamfPolicy")
//#endif
//                                .foregroundColor(.blue)
//                            }
//                        }
#endif
                    }
                    
                    .navigationViewStyle(DefaultNavigationViewStyle())
                    
                } else {
                    
                    ProgressView {
                        Text("Loading")
                            .font(.title)
                            .progressViewStyle(.horizontal)
                    }
                }
            }
        }
        
        
        //              ################################################################################
        //              onAppear
        //              ################################################################################
        
        .onAppear {

          
                
            Task {
                try await networkController.getAllPolicies(server: server, authToken: networkController.authToken)

                try await scopingController.getLdapServers(server: server, authToken: networkController.authToken)
            }
        }
//        .frame(minWidth: 100, minHeight: 100, alignment: .leading)
    }
    

    
    private func getAllPolicies() {
        print("Clicking Button")
    }

    private func applyRememberedPolicySelection() {
        guard let remembered = networkController.lastSelectedPolicyJamfId else { return }
        guard networkController.policies.contains(where: { $0.jamfId == remembered }) else { return }
        if selection != [remembered] {
            selection = [remembered]
        }
    }
    
    var searchResults: [Policy] {
        if searchText.isEmpty {
            return networkController.policies
        } else {
            return networkController.policies.filter { $0.name.lowercased().contains(searchText.lowercased())}
        }
    }
}



//struct ItemView_Previews: PreviewProvider {
//    static var previews: some View {
//        ItemView()
//    }
//}
