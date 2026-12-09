import SwiftUI
import UniformTypeIdentifiers
import UnboundCore

struct DevConsoleView: View {
    @State private var model = DevConsoleModel()
    @State private var newBottleName = ""
    @State private var askingName = false
    @State private var picking = false

    var body: some View {
        Form {
            Section("Sistema") {
                LabeledContent("Rosetta 2", value: model.rosettaOK ? String(localized: "Instalado") : String(localized: "Falta"))
                LabeledContent("Wine", value: model.wineRoot == nil ? String(localized: "Falta") : Runtimes.wine.version)
                LabeledContent("DXVK", value: model.dxvkRoot == nil ? String(localized: "Falta") : Runtimes.dxvk.version)
                if let p = model.installProgress {
                    ProgressView(value: p)
                } else if model.wineRoot == nil || model.dxvkRoot == nil {
                    Button("Instalar") { Task { await model.installRuntimes() } }
                        .disabled(!model.rosettaOK)
                }
            }

            Section("Bottles") {
                ForEach(model.bottles) { b in
                    BottleRow(model: model, bottle: b)
                }
                Button("Nuevo bottle…") { askingName = true }
                    .disabled(model.wineRoot == nil)
            }

            Section("Abrir") {
                Button("Abrir .exe…") { picking = true }
                    .disabled(model.selectedBottleID == nil)
                if let log = model.lastLog {
                    HStack {
                        Text(log.lastPathComponent).font(.caption.monospaced()).foregroundStyle(.secondary)
                        Button("Mostrar en Finder") { model.revealLog() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 560, minHeight: 480)
        .task { await model.refresh() }
        .alert("Nuevo bottle", isPresented: $askingName) {
            TextField("Nombre", text: $newBottleName)
            Button("Crear") {
                let name = newBottleName
                newBottleName = ""
                Task { await model.createBottle(named: name) }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("Algo salió mal", isPresented: Binding(get: { model.errorMessage != nil },
                                                    set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .fileImporter(isPresented: $picking,
                      allowedContentTypes: [UTType(filenameExtension: "exe"), UTType(filenameExtension: "msi")].compactMap { $0 }) { result in
            guard case .success(let url) = result,
                  let b = model.bottles.first(where: { $0.id == model.selectedBottleID }) else { return }
            Task { await model.open(url, in: b) }
        }
    }
}

private struct BottleRow: View {
    let model: DevConsoleModel
    let bottle: Bottle

    private var isSelected: Binding<Bool> {
        Binding(get: { model.selectedBottleID == bottle.id },
                set: { if $0 { model.selectedBottleID = bottle.id } })
    }

    private var backend: Binding<GraphicsBackend> {
        Binding(get: { bottle.backend },
                set: { value in Task { await model.setBackend(value, for: bottle) } })
    }

    var body: some View {
        HStack {
            Toggle(isOn: isSelected) { Text(bottle.name) }
                .toggleStyle(.checkbox)
            Spacer()
            Picker("Capa gráfica", selection: backend) {
                ForEach(GraphicsBackend.allCases, id: \.self) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .labelsHidden()
            .frame(width: 130)
            if !bottle.dxvkInstalled {
                Button("Instalar DXVK") { Task { await model.installDXVK(in: bottle) } }
                    .disabled(model.dxvkRoot == nil)
            }
            Button("Borrar", role: .destructive) { Task { await model.delete(bottle) } }
        }
    }
}
