//
//  PolicyScriptsTabView.swift
//  Man1fest0
//
//  Created by Amos Deane on 12/07/2024.
//

import SwiftUI
import AEXML

struct PolicyScriptsTabView: View {
    
    var server: String
    var resourceType: ResourceType
    // Local snapshot to avoid following the shared controller directly
    var localPolicyDetailed: PolicyDetailed? = nil
    @State private var searchText = ""

    //    ########################################################################################
    //    EnvironmentObject
    //    ########################################################################################
    
    @EnvironmentObject var networkController: NetBrain
    
    @EnvironmentObject var xmlController: XmlBrain
    
    @EnvironmentObject var policyController: PolicyBrain
    
    @EnvironmentObject var scopingController: ScopingBrain
    
    @EnvironmentObject var progress: Progress
    
    @EnvironmentObject var layout: Layout
    
    //    ########################################################################################
    //    EnvironmentObject - end
    //    ########################################################################################
    
    @State private var selectedResourceType = ResourceType.policyDetail

    @State var computerGroupFilter = ""

    
    //  ########################################################################################
    //  Policy
    //  ########################################################################################
    
    @State var policyName = ""
    var policyID: Int

    //  ########################################################################################
    //  Script
    //  ########################################################################################
    
    @State var scriptName = ""
    @State var scriptID = ""
    @State var priority = ""

    //  ########################################################################################
    //  Selections
    //  ########################################################################################
    
    @Binding var computerGroupSelection: Set<ComputerGroup>
    @State private var selection: PolicyScripts? = nil
    // Track the selection by Jamf ID rather than by the ScriptClassic value itself.
    // ScriptClassic includes a random `id = UUID()` in its Hashable conformance, so every
    // time the scripts list is re-fetched the previously selected value no longer matches
    // any picker tag - which caused the wrong (first) script to be added.
    @State private var selectedScriptId: Int = 0
    @State private var isAddingScript: Bool = false

    private var filteredScripts: [ScriptClassic] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return networkController.scripts }
        return networkController.scripts.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    private var selectedScript: ScriptClassic? {
        guard selectedScriptId != 0 else { return nil }
        return networkController.scripts.first { $0.jamfId == selectedScriptId }
    }
    @State var listSelection: PolicyScripts = PolicyScripts(id:(UUID(uuidString: "") ?? UUID()) , jamfId: 0, name: "")
    @State var pickerSelectedScript = 1

    @State private var selectedNumber = 0

    //  ########################################################################################
    
    @State var scriptParameter4: String = ""
    @State var scriptParameter5: String = ""
    @State var scriptParameter6: String = ""
    @State var scriptParameter7: String = ""
    @State var scriptParameter8: String = ""
    @State var scriptParameter9: String = ""
    @State var scriptParameter10: String = ""
    @State var scriptParameter11: String = ""
//    @State var priority: String = "Before"
    
    
    @State var command: String = ""
    // Confirmation states for removals
    @State private var showingRemoveScriptConfirm: Bool = false
    @State private var showingRemoveAllScriptsConfirm: Bool = false
    
    var body: some View {
        
        ScrollView {
            
            VStack(alignment: .leading) {
                
                Group {
                    
                    // #################################################################
                    //              SCRIPTS
                    // #################################################################
                    
                    // #################################################################
                    //              List scripts
                    // #################################################################
                    
                    // Compute a local, simple value for scripts to avoid a very complex
                    // inline expression that the Swift compiler struggles to type-check.
                    let scripts: [PolicyScripts] = (localPolicyDetailed ?? networkController.policyDetailed)?.scripts ?? []

                    if scripts.count > 0 {
                        Text("Assigned Scripts:\(scripts.count)").bold()
#if os(macOS)
                        
                        List(scripts, id: \.self, selection: $listSelection) { script in
                            NavigationLink(destination: PolicyScriptsTabViewDetail(script: script, policyID: policyID, server: server)) {
                                HStack {
                                    
                                    Text(script.name ?? "")
                                    if script.parameter4 != "" {
                                        Image(systemName: "4.circle").bold()
                                            .foregroundColor(.red)
                                        Text(script.parameter4 ?? "" )
                                    }
                                    if script.parameter5 != "" {
                                        Image(systemName: "5.circle").bold()
                                            .foregroundColor(.red)
                                        Text(script.parameter5 ?? "" )
                                    }
                                    if script.parameter6 != "" {
                                        Image(systemName: "6.circle").bold()
                                            .foregroundColor(.red)
                                        Text(script.parameter6 ?? "" )
                                    }
                                    if script.parameter7 != "" {
                                        Image(systemName: "7.circle").bold()
                                            .foregroundColor(.red)
                                        Text(script.parameter7 ?? "" )
                                    }
                                    if script.parameter8 != "" {
                                        Image(systemName: "8.circle").bold()
                                            .foregroundColor(.red)
                                        Text(script.parameter8 ?? "" )
                                    }
                                    if script.parameter9 != "" {
                                        Image(systemName: "9.circle").bold()
                                            .foregroundColor(.red)
                                        Text(script.parameter9 ?? "" )
                                    }
                                    if script.parameter10 != "" {
                                        Image(systemName: "10.circle").bold()
                                            .foregroundColor(.red)
                                        Text(script.parameter10 ?? "" )
                                    }
                                    if script.parameter11 != "" {
                                        Image(systemName: "11.circle").bold()
                                            .foregroundColor(.red)
                                        Text(script.parameter11 ?? "" )
                                    }
                                    if script.priority != "" {
                                        Text(script.priority ?? "" )
                                    }
                                }
                            }
                        }
                        .frame(minHeight: 100)
                        .frame(minWidth: 120, maxWidth: .infinity)
#else
                        List((localPolicyDetailed ?? networkController.policyDetailed)?.scripts ?? [PolicyScripts](), id: \.self) { script in
                            HStack {
                                Image(systemName: "applescript")
                                Text(script.name ?? "" )
                            }
                        }
                        .frame(minHeight: 0)
#endif
                    }
                    
                    //  ################################################################################
                    //  Edit scripts parameters
                    //  ################################################################################
                    
                    //    ##################################################
                    //    replaceScriptParameter
                    //    ##################################################
                    
                    
                    HStack {
                        Button(action: {
                            print("-----------------------------")
                            print("replaceScriptParameter button was tapped")
                            
                            progress.showProgress()
                            progress.waitForABit()
                            
                            xmlController.replaceScriptParameter(authToken: networkController.authToken, resourceType: ResourceType.policyDetail, server: server, policyID: String(describing: policyID), currentPolicyAsXML: xmlController.currentPolicyAsXML, selectedScriptNumber: pickerSelectedScript, parameter4: scriptParameter4, parameter5: scriptParameter5, parameter6: scriptParameter6, parameter7: scriptParameter7, parameter8: scriptParameter8, parameter9: scriptParameter9, parameter10: scriptParameter10, parameter11: scriptParameter11, priority: priority )
                            
                            // Full refresh (detailed policy + XML tree) so subsequent edits use current data
                            requestPolicyRefresh(for: String(describing: policyID))
                        }) {
                            Text("Update Parameter")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                        .help("Update the chosen script parameter(s) for this policy and refresh details.")
                        
                        LazyVGrid(columns: layout.threeColumns) {
                            Picker("Script", selection: $pickerSelectedScript) {
                                ForEach(0..<10) {
                                    Text("\($0)")
                                }
                                Text("You selected: \(pickerSelectedScript)")
                            }
                            
                            .onChange(of: pickerSelectedScript) { newValue in
                                print("pickerSelectedScript changed to \(pickerSelectedScript)")
                            }
                            .onAppear {
                                print("pickerSelectedScript is currently:\(pickerSelectedScript)")
                                //                            if pickerSelectedScript.isEmpty != true {
                                //                                print("Setting numbers picker default")
                                //                                pickerSelectedScript = 0 }
                            }
                            TextField("parameter4", text: $scriptParameter4)
                        }
                    }
                    
                    // Replaced DisclosureGroup("More Parameters") with ProminentDisclosure
                    ProminentDisclosure(indicatorColor: .accentColor) {
                        Text("More Parameters")
                            .font(.headline)
                    } content: {
                        HStack {
//                            LazyVGrid(columns: layout.columns) {
                            OutlinedTextField("parameter5", text: $scriptParameter5)
                            OutlinedTextField("parameter6", text: $scriptParameter6)
                                OutlinedTextField("parameter7", text: $scriptParameter7)
//                            }
                        }
                        HStack {
//                            LazyVGrid(columns: layout.columns) {
                            OutlinedTextField("parameter8", text: $scriptParameter8)
                            OutlinedTextField("parameter9", text: $scriptParameter9)
                            OutlinedTextField("parameter10", text: $scriptParameter10)
                            OutlinedTextField("parameter11", text: $scriptParameter11)
//                            }
                        }
                        
                        HStack {
                            LazyVGrid(columns: layout.columns) {
                                OutlinedTextField("before/after", text: $priority)
                            }
                        }
                    }
                    
                    // Replaced DisclosureGroup("Notes") with ProminentDisclosure
                    ProminentDisclosure(indicatorColor: .accentColor) {
                        Text("Notes")
                            .font(.headline)
                    } content: {
                        VStack() {
                            NotesView()
                        }
                        .frame(minHeight: 60, alignment: .leading)
                    }
                    
                    Divider()
                    
                }
                
                
                // Replaced DisclosureGroup("Add/Remove Scripts") with ProminentDisclosure
                ProminentDisclosure(indicatorColor: .accentColor) {
                    Text("Add/Remove Scripts")
                        .font(.headline)
                } content: {
                    
                    //  ################################################################################
                    //              Scripts picker
                    //  ################################################################################
                    
                    HStack {
                        
                        LazyVGrid(columns: layout.threeColumns, spacing: 10) {

                            
                            // Mirror the filtered picker below: allow filtering by name and guard optional names
                            Picker(selection: $selectedScriptId, label: Text("Scripts").bold()) {
                                Text("Select a script…").tag(0)
                                ForEach(filteredScripts, id: \.jamfId) { script in
                                    Text(script.name)
                                        .tag(script.jamfId)
                                }
                            }
                            .onChange(of: searchText) { _ in
                                // Never keep a hidden selection: if the filter hides the
                                // selected script, clear it so what is shown is what is added.
                                if selectedScriptId != 0 && !filteredScripts.contains(where: { $0.jamfId == selectedScriptId }) {
                                    selectedScriptId = 0
                                }
                            }
                            
                            // Filter field for the Scripts picker
                            TextField("Filter scripts", text: $searchText)
#if os(macOS)
                                .textFieldStyle(.plain)
#else
                                .textFieldStyle(.roundedBorder)
#endif
                                .frame(minWidth: 160)
                                .padding(.bottom, 6)
                        }
                        
                        //  ################################################################################
                        //              Add script
                        //  ################################################################################
                        
                        Button(action: {
                            guard let script = selectedScript else {
                                print("addScriptToPolicy - no script selected; nothing to add")
                                return
                            }
                            // Snapshot every value now so later UI/state changes can't alter what is sent
                            let policyIdString = String(describing: policyID)
                            let authToken = networkController.authToken
                            let p4 = scriptParameter4, p5 = scriptParameter5, p6 = scriptParameter6, p7 = scriptParameter7
                            let p8 = scriptParameter8, p9 = scriptParameter9, p10 = scriptParameter10, p11 = scriptParameter11
                            let prio = priority
                            
                            progress.showProgress()
                            progress.waitForABit()
                            isAddingScript = true
                            print("Adding script:\(script.name) (id \(script.jamfId)) to policy \(policyIdString)")
                            
                            Task {
                                defer { Task { @MainActor in isAddingScript = false } }
                                do {
                                    // Always edit a fresh copy of THIS policy's XML. The shared
                                    // xmlController.aexmlDoc can be stale, empty or belong to another
                                    // policy, which caused existing scripts to be wiped on PUT.
                                    let freshXML = try await xmlController.getPolicyAsXMLaSync(server: server, policyID: policyID, authToken: authToken)
                                    let freshDoc = try AEXMLDocument(xml: Data(freshXML.utf8))
                                    await MainActor.run {
                                        xmlController.addScriptToPolicy(xmlContent: freshDoc, xmlContentString: freshXML, authToken: authToken, resourceType: ResourceType.policyDetail, server: server, policyId: policyIdString, scriptName: script.name, scriptId: String(describing: script.jamfId), scriptParameter4: p4, scriptParameter5: p5, scriptParameter6: p6, scriptParameter7: p7, scriptParameter8: p8, scriptParameter9: p9, scriptParameter10: p10, scriptParameter11: p11, priority: prio, newPolicyFlag: false)
                                        requestPolicyRefresh(for: policyIdString)
                                    }
                                } catch {
                                    print("addScriptToPolicy - failed to load current policy XML, aborting so existing scripts are not overwritten: \(error)")
                                }
                            }
                            
                        }) {
                            HStack(spacing: 10) {
                                Image(systemName: "plus.app.fill")
                                Text("Add")
                            }
                        }
                        .disabled(selectedScript == nil || isAddingScript)
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                        .help("Add the selected script to this policy with provided parameters.")
                        
                        
                        //  ################################################################################
                        //              Remove script
                        //  ################################################################################
                        
                        
                        Button(action: {
                            // Show confirmation before removing a single script
                            showingRemoveScriptConfirm = true
                        }) {
                            HStack(spacing: 10) {
                                Image(systemName: "plus.app.fill")
                                Text("Remove")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .help("Remove the selected script from this policy.")
                        .alert("Remove selected script?", isPresented: $showingRemoveScriptConfirm) {
                            Button("Proceed", role: .destructive) {
                                progress.showProgress()
                                progress.waitForABit()
                                // Pass listSelection.jamfId as optional Int? (nil if 0)
                                let _: Int? = listSelection.jamfId == 0 ? nil : listSelection.jamfId
                                xmlController.removeScriptFromPolicy(xmlContent: xmlController.aexmlDoc, authToken: networkController.authToken, server: server, policyId: String(describing: policyID), selectedScriptName: listSelection.name ?? "", selectedScriptId: listSelection.jamfId)
                                requestPolicyRefresh(for: String(describing: policyID))
                            }
                            Button("Cancel", role: .cancel) { }
                        } message: {
                            Text("This will remove the selected script from the policy. This action cannot be undone. Proceed?")
                        }
                        //                    .disabled(listedScript.jamfId == 0 && listedScript.name == "")
                        
                        //  ################################################################################
                        //              Remove all scripts in policy
                        //  ################################################################################
                        
                        Button(action: {
                            // Confirm before removing all scripts
                            showingRemoveAllScriptsConfirm = true
                        }) {
                            HStack(spacing: 10) {
                                Image(systemName: "minus.square.fill.on.square.fill")
                                Text("Clear")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .help("Remove all scripts currently assigned to this policy.")
                        .alert("Remove all scripts?", isPresented: $showingRemoveAllScriptsConfirm) {
                            Button("Proceed", role: .destructive) {
                                progress.showProgress()
                                progress.waitForABit()
                                networkController.separationLine()
                                print("Confirmed: Removing all scripts in policy:\(String(describing: policyID))")
                                xmlController.removeAllScriptsFromPolicy(xmlContent: xmlController.aexmlDoc, authToken: networkController.authToken, server: server, policyId: String(describing: policyID))
                                requestPolicyRefresh(for: String(describing: policyID))
                            }
                            Button("Cancel", role: .cancel) { }
                        } message: {
                            Text("This will remove all scripts from the policy. This action cannot be undone. Proceed?")
                        }
                        
                    }
                }
                
                
                // Replaced DisclosureGroup("Add Individual Command/s To Run In Policy") with ProminentDisclosure
                ProminentDisclosure(indicatorColor: .accentColor) {
                    Text("Add Individual Command/s To Run In Policy")
                        .font(.headline)
                } content: {

                    //  ################################################################################
                    //  Add custom command in policy4
                    //  ################################################################################

                    // PlainTextEditor disables smart quotes/dashes/autocorrect and
                    // normalizes pasted text to ASCII so the command runs correctly
                    // as a shell command on the device.
                    PlainTextEditor(text: $command)
                        .frame(minHeight: 20)
                        .frame(maxHeight: 40)
                        .border(Color.gray)

                    HStack {
                        Button(action: {
                            
                            progress.showProgress()
                            progress.waitForABit()
                            networkController.separationLine()
                            print("Add custom command to policy:\(String(describing: policyID))")
                            policyController.addCustomCommand(server: server, authToken: networkController.authToken, policyID: String(describing: policyID), command: command)
                        }) {
                            HStack {
                                Image(systemName: "keyboard")
                                Text("Add Individual Command To Policy")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                        .help("Add a custom shell command to be run by this policy.")
                        
                        Button(action: {
                            
                            progress.showProgress()
                            progress.waitForABit()
                            networkController.separationLine()
                            print("Clear custom commands:\(String(describing: policyID))")
                            policyController.clearCustomCommand(server: server, authToken: networkController.authToken, policyID: String(describing: policyID), command: "")
                        }) {
                            HStack {
                                Image(systemName: "keyboard")
                                Text("Clear Individual Commands")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .help("Clear Individual Commands")
                    }
                }
                Spacer()
            }
            .frame(minWidth: 400, alignment: .leading)
            .padding()
            .onAppear() {
                
                if  networkController.scripts.count <= 1 {
                     print("Fetching scripts")
                     print("Script count is:\(networkController.scripts.count))")
      Task { try? await networkController.getAllScripts() }
                 } else {
                     print("script data is available")
                 }
             }
         }
     }
}

// Close PolicyScriptsTabView struct

// Minimal inline detail view so the NavigationLink can resolve the type without
// requiring the file to be added to the Xcode project. This mirrors the
// standalone `PolicyScriptsTabViewDetail` behavior and is intentionally
// lightweight.
#if os(macOS)
struct PolicyScriptsTabViewDetail: View {
    var script: PolicyScripts
    var policyID: Int
    var server: String

    @EnvironmentObject var xmlController: XmlBrain
    @EnvironmentObject var networkController: NetBrain
    @EnvironmentObject var progress: Progress
    @EnvironmentObject var layout: Layout

    @State private var parameter4: String = ""
    @State private var parameter5: String = ""
    @State private var parameter6: String = ""
    @State private var parameter7: String = ""
    @State private var parameter8: String = ""
    @State private var parameter9: String = ""
    @State private var parameter10: String = ""
    @State private var parameter11: String = ""
    @State private var priority: String = ""
    @State private var selectedScriptNumber: Int = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(script.name ?? "").font(.title2).bold()

                Group {
                    HStack { Text("Parameter 4:") ; TextField("parameter4", text: $parameter4) }
                    HStack { Text("Parameter 5:") ; TextField("parameter5", text: $parameter5) }
                    HStack { Text("Parameter 6:") ; TextField("parameter6", text: $parameter6) }
                    HStack { Text("Parameter 7:") ; TextField("parameter7", text: $parameter7) }
                    HStack { Text("Parameter 8:") ; TextField("parameter8", text: $parameter8) }
                    HStack { Text("Parameter 9:") ; TextField("parameter9", text: $parameter9) }
                    HStack { Text("Parameter 10:") ; TextField("parameter10", text: $parameter10) }
                    HStack { Text("Parameter 11:") ; TextField("parameter11", text: $parameter11) }
                    HStack {
                        Text("Priority:")
                        TextField("Before/After", text: $priority).frame(minWidth: 120)
                    }
                }

                HStack {
                    Picker("Script Index", selection: $selectedScriptNumber) {
                        ForEach(1..<10) { i in Text("\(i)") }
                    }
                    .pickerStyle(.menu)

                    Spacer()

                    Button("Update Parameter") {
                        progress.showProgress()
                        progress.waitForABit()

                        xmlController.replaceScriptParameter(authToken: networkController.authToken, resourceType: ResourceType.policyDetail, server: server, policyID: String(describing: policyID), currentPolicyAsXML: xmlController.currentPolicyAsXML, selectedScriptNumber: selectedScriptNumber, parameter4: parameter4, parameter5: parameter5, parameter6: parameter6, parameter7: parameter7, parameter8: parameter8, parameter9: parameter9, parameter10: parameter10, parameter11: parameter11, priority: priority)

                        // Full refresh (detailed policy + XML tree) so subsequent edits use current data
                        requestPolicyRefresh(for: String(describing: policyID))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                }

                Spacer()
            }
            .padding()
            .onAppear {
                parameter4 = script.parameter4 ?? ""
                parameter5 = script.parameter5 ?? ""
                parameter6 = script.parameter6 ?? ""
                parameter7 = script.parameter7 ?? ""
                parameter8 = script.parameter8 ?? ""
                parameter9 = script.parameter9 ?? ""
                parameter10 = script.parameter10 ?? ""
                parameter11 = script.parameter11 ?? ""
                priority = script.priority ?? ""
            }
        }
    }
}
#endif

//#Preview {
//    PolicyEditTabView()
//}
