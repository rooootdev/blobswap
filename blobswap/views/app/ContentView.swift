//
//  ContentView.swift
//  blobswap
//
//  Created by ruter on 12.12.26.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var state: AppState
    
    @State private var show_confirm = false
    @State private var show_settings = false
    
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
        }
    }
}
