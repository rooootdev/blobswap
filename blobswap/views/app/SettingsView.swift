//
//  SettingsView.swift
//  blobswap
//
//  Created by ruter on 12.12.26.
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var state: AppState
    
    @AppStorage("ka_on") private var ka_on = true
    @AppStorage("dismiss_after_import") private var dismiss_after_import = false
    
    @State private var show_confirm_1: Bool = false // clear token
    @State private var show_confirm_2: Bool = false // respring
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        if let url = URL(string: "https://github.com/rooootdev/blobswap"),
                           UIApplication.shared.canOpenURL(url) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        HStack {
                            if let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
                               let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
                               let files = primary["CFBundleIconFiles"] as? [String],
                               let icon = files.last,
                               let img = UIImage(named: icon) {
                                Image(uiImage: img)
                                    .resizable()
                                    .frame(width: 45, height: 45)
                                    .cornerRadius(12)
                            }
                            
                            VStack(alignment: .leading) {
                                Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                                     ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
                                     ?? "Unknown App")
                                .font(.headline)
                                
                                Text("\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .fontWeight(.semibold)
                                .foregroundStyle(.tertiary)
                                .imageScale(.small)
                        }
                    }
                    .foregroundColor(.primary)
                } footer: {
                    Text("Give this app a star on GitHub if you like it!")
                }
                
                Section {
                    TextField("path", text: $state.path)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                } header: {
                    Label("Target", systemImage: "mappin.and.ellipse")
                } footer: {
                    Text("Changing this may cause the Tweaks to stop working.")
                }
                
                Section {
                    HStack {
                        if state.hide_token {
                            if state.token != "Failed to get token." {
                                SecureField("Token", text: .constant(state.token))
                                    .disabled(true)
                            } else {
                                Text(state.token)
                            }
                        } else {
                            Text(state.token.isEmpty ? "No token set." : state.token)
                        }
                        
                        Spacer()
                        
                        Button {
                            UIPasteboard.general.string = state.token
                        } label: {
                            Image(systemName: "document.on.document")
                        }
                    }
                    .contextMenu {
                        Text("Class: \(state.token.split(separator: ";").first { $0.contains("com.apple") }.map(String.init) ?? "N/A")")
                        Text("Path: \(state.token.split(separator: ";").last.map(String.init) ?? "N/A")")
                        
                        Button {
                            UIPasteboard.general.string = state.token
                        } label: {
                            Label("Copy token", systemImage: "doc.on.doc")
                        }
                    }
                    .lineLimit(1)
                    
                    if !state.valid {
                        Button {
                            state.issue_token()
                        } label: {
                            Text(state.token.isEmpty ? "Get token" : state.token == "Failed to get token." ? "Retry" : "Get new token")
                        }
                    } else {
                        Button {
                            show_confirm_1 = true
                        } label: {
                            Text("Clear token")
                        }
                        .foregroundColor(.red)
                    }
                } header: {
                    Label("Token", systemImage: "lock.shield")
                } footer: {
                    if !state.valid && !state.token.isEmpty && state.token != "Failed to get token." {
                        Text("Your sandbox token is invalid.")
                    }
                }
                
                Group {
                    Section {
                        if state.carrier_path != nil {
                            Button("Clear Local Carrier", role: .destructive) {
                                state.clear_carrier()
                            }
                        }
                    } header: {
                        Label("Settings", systemImage: "gear")
                    }
                    
                    Section {
                        PlainToggle(text: "Auto-generate sandbox token", infoType: .info, infoMessage: "When enabled, a new sandbox token is generated on launch if the saved token is missing or invalid.", isOn: $state.auto_token)
                        
                        PlainToggle(text: "Keep Alive", infoType: .info, infoMessage: "Keeps the app running in the background after you close it, allowing it to remain active.", isOn: $ka_on)
                            .onChange(of: ka_on) { _, enabled in
                                if enabled {
                                    live()
                                } else {
                                    let_die()
                                }
                            }
                        
                        PlainToggle(text: "Dismiss after importing", infoType: .info, infoMessage: "When enabled, the Tendies explorer will close automatically after importing a .tendies file into PosterBoard.", isOn: $dismiss_after_import)
                    }
                }
                .listSectionSpacing(10)
                
                Section {
                    Button {
                        show_confirm_2 = true
                    } label: {
                        Text("Respring")
                    }
                } header: {
                    Label("Tools", systemImage: "wrench.and.screwdriver")
                } footer: {
                    Text("Respring method by [neon](https://github.com/neonmodder123), swift implementation by [skadz](https://github.com/skadz108).")
                }
                
                Section {
                    Credit(name: "roooot", role: "Main developer", profile: URL(string: "https://github.com/rooootdev")!)
                    Credit(name: "lost", role: "hotd0g", profile: URL(string: "https://github.com/lostfnm")!)
                    Credit(name: "jailbreak.party", role: "PartyUI", profile: URL(string: "https://github.com/jailbreakdotparty")!)
                    Credit(name: "SerStars", role: "Tendies repository", profile: URL(string: "https://github.com/SerStars")!)
                } header: {
                    Label("Credits", systemImage: "person.3")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Text("Done")
                        }
                    }
                }
            }
            .alert("Are you sure?", isPresented: $show_confirm_1) {
                Button("Confirm", role: .destructive) {
                    state.token = ""
                }
            } message: {
                Text("Confirm that you want to clear your sandbox token")
            }
            .alert("Are you sure?", isPresented: $show_confirm_2) {
                Button("Cancel") {
                    show_confirm_2 = false
                }
                
                Button("Confirm") {
                    state.respring()
                }
            } message: {
                Text("Confirm that you want to respring.")
            }
        }
    }
    
}

struct Credit: View {
    let name: String
    let role: String
    let profile: URL

    private var pfp: URL? {
        URL(string: profile.absoluteString + ".png")
    }

    var body: some View {
        HStack(alignment: .top) {
            AsyncImage(url: pfp) { image in
                image
                    .resizable()
                    .scaledToFill()
            } placeholder: {
                ProgressView()
            }
            .frame(width: 40, height: 40)
            .clipShape(Circle())

            VStack(alignment: .leading) {
                Text(name)
                    .font(.headline)

                Text(role)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()
        }
        .onTapGesture {
            UIApplication.shared.open(profile)
        }
    }
}
