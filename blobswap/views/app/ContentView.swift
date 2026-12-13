//
//  ContentView.swift
//  blobswap
//
//  Created by ruter on 12.12.26.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @EnvironmentObject var state: AppState
    
    @State private var show_confirm = false
    @State private var show_settings = false
    @State private var show_carrier_picker = false
    @State private var show_file_browser = false
    @State private var selected_path = "/private/var/mobile/Containers/"
    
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
                    
                    Button {
                        show_file_browser = true
                    } label: {
                        HStack {
                            Picker("File Browser", selection: $selected_path) {
                                Text("Containers").tag("/private/var/mobile/Containers/")
                                Text("Library").tag("/private/var/mobile/Library/")
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .fontWeight(.semibold)
                                .foregroundStyle(.tertiary)
                                .imageScale(.small)
                                .padding(.trailing, 4)
                        }
                    }
                    .buttonStyle(.plain)

                } header: {
                    Label("Tweaks", systemImage: "paintbrush")
                }
                .disabled(!state.valid)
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
            .sheet(isPresented: $show_carrier_picker) {
                CarrierFolderPicker { url in
                    state.set_carrier(url: url)
                    state.issue_token()
                }
            }
            .navigationDestination(isPresented: $show_file_browser) {
                SantanderView(selected_path)
            }
        }
    }
}

private struct CarrierFolderPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.folder],
            asCopy: false
        )
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let parent: CarrierFolderPicker

        init(_ parent: CarrierFolderPicker) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            parent.onPick(url)
            parent.dismiss()
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.dismiss()
        }
    }
}
