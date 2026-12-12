//
//  ContentView.swift
//  blobswap
//
//  Created by ruter on 12.12.26.
//

import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var state: AppState
    
    @State private var show_confirm = false
    @State private var show_settings = false
    @State private var show_carrier_picker = false
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    LogView()
                        .modifier(TerminalPlatter())
                } header: {
                    Label("Logs", systemImage: "apple.terminal")
                }
                
                Section {
                    NavigationLink {
                        PosterView()
                    } label: {
                        Text("PosterBoard")
                    }
                    
                    NavigationLink {
                        SantanderView("/private/var/mobile/Containers/Data/Application/")
                    } label: {
                        Text("HouseArrest")
                    }
                    
                    NavigationLink {
                        SantanderView("/private/var/mobile/Containers/")
                    } label: {
                        Text("File Browser")
                    }
                } header: {
                    Label("Tweaks", systemImage: "paintbrush")
                }
                .disabled(state.path != "/private/var/mobile/Containers/" || !state.valid)
            }
            .navigationTitle("blob_swap")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack {
                        Button {
                            show_settings = true
                        } label: {
                            Image(systemName: "gear")
                        }
                    }
                }
            }
            .sheet(isPresented: $show_settings) {
                SettingsView()
            }
            .alert("Carrier Required", isPresented: $state.request_carrier_setup) {
                Button {
                    show_carrier_picker = true
                } label: {
                    Text("Choose Folder")
                }
                
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Select any folder under On My iPhone so blobswap can create a carrier bookmark. The folder contents will not be read.")
            }
            .fileImporter(isPresented: $show_carrier_picker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                state.set_carrier(url: url)
                state.issue_token()
            }
        }
    }
}
