import SwiftUI
import UIKit
import VaultKit

/// Which phones the imported provisioning profiles are valid for — and whether *this* phone is
/// one of them. That second question is the "profile cannot be installed on this device" error:
/// iOS only runs apps signed with a profile that lists the phone's UDID.
///
/// Sideforge can't read its own UDID (iOS has no public API for it) or add a device to a profile
/// (that needs an Apple Developer login), so this screen is honest about its limits: it shows what
/// the profiles say, and compares it with a UDID the user supplies — most easily by tapping "This
/// is this phone" on the matching row below.
struct DevicesView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var profiles: [ProvisioningProfileInfo] = []
    @State private var thisUDID: String? = DeviceSettings.thisDeviceUDID
    @State private var udidText = ""
    @State private var udidError: String?
    @State private var renamingDevice: DeviceCoverage.Device?
    @State private var renameText = ""
    @State private var labelRevision = 0 // bumped on rename so rows re-read their labels

    private var devices: [DeviceCoverage.Device] { DeviceCoverage.devices(in: profiles) }

    var body: some View {
        List {
            thisDeviceSection
            devicesSection
        }
        .navigationTitle("Devices")
        .task { await reload() }
        .refreshable { await reload() }
        .alert("Name This Device", isPresented: Binding(get: { renamingDevice != nil }, set: { if !$0 { renamingDevice = nil } })) {
            TextField("e.g. Moe's iPhone", text: $renameText)
            Button("Save") {
                if let device = renamingDevice {
                    DeviceSettings.setLabel(renameText, forUDID: device.udid)
                    labelRevision += 1
                }
                renamingDevice = nil
            }
            Button("Cancel", role: .cancel) { renamingDevice = nil }
        }
    }

    // MARK: - This device

    private var thisDeviceSection: some View {
        Section {
            LabeledContent(UIDevice.current.model, value: "iOS \(UIDevice.current.systemVersion)")

            if let thisUDID {
                LabeledContent("UDID") {
                    Text(thisUDID)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                }
                verdictRow(for: thisUDID)
                Button("Forget This UDID", role: .destructive) {
                    DeviceSettings.thisDeviceUDID = nil
                    self.thisUDID = nil
                }
            } else {
                Text("Tell Sideforge this phone's UDID and it can warn you when a profile won't install here. Tap “This is this phone” on a row below, or paste it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                TextField("00008140-000578A02143401C", text: $udidText)
                    .font(.system(.body, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onSubmit { saveTypedUDID() }
                HStack {
                    PasteButton(payloadType: String.self) { strings in
                        udidText = strings.first ?? ""
                        saveTypedUDID()
                    }
                    Spacer()
                    Button("Save", action: saveTypedUDID)
                        .disabled(udidText.isEmpty)
                }
                if let udidError {
                    Text(udidError).font(.caption).foregroundStyle(.red)
                }
            }
        } header: {
            Text("This Device")
        } footer: {
            if thisUDID == nil {
                Text("Find your UDID on a Mac: connect the phone, open Finder, select it, and click the line under its name until the UDID shows (right-click to copy).")
            }
        }
    }

    @ViewBuilder
    private func verdictRow(for udid: String) -> some View {
        switch DeviceCoverage.verdict(forUDID: udid, in: profiles) {
        case .noProfiles:
            Label("Import a provisioning profile to check coverage.", systemImage: "questionmark.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .covered(let covering):
            Label("Covered by \(covering.map(\.name).formatted())", systemImage: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.green)
        case .onlyExpired(let covering):
            Label("Only in expired profiles (\(covering.map(\.name).formatted())). Import a fresh one.", systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.orange)
        case .notCovered:
            Label("Not in any imported profile — apps signed with these won't install on this phone. Regenerate the profile with this device added, then import it.", systemImage: "xmark.octagon.fill")
                .font(.callout)
                .foregroundStyle(.red)
        }
    }

    // MARK: - Devices in profiles

    private var devicesSection: some View {
        Section {
            if profiles.isEmpty {
                ContentUnavailableView {
                    Label("No Profiles Yet", systemImage: "iphone.slash")
                } description: {
                    Text("Import a .mobileprovision in Settings → Provisioning Profiles and the devices it covers will appear here.")
                }
                .listRowBackground(Color.clear)
            } else if devices.isEmpty {
                Text("The imported profiles don't list specific devices (enterprise or App Store profiles aren't tied to a device).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(devices) { device in
                    deviceRow(device)
                }
            }
        } header: {
            if !devices.isEmpty { Text("Devices in Your Profiles (\(devices.count))") }
        } footer: {
            if !devices.isEmpty {
                Text("To add a device, register its UDID in your Apple Developer account and regenerate the profile — Sideforge can't do that for you.")
            }
        }
    }

    private func deviceRow(_ device: DeviceCoverage.Device) -> some View {
        let isThisPhone = thisUDID.map { DeviceCoverage.normalized($0) == DeviceCoverage.normalized(device.udid) } ?? false
        let label = DeviceSettings.label(forUDID: device.udid)
        _ = labelRevision
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: isThisPhone ? "iphone.gen3.circle.fill" : "iphone.gen3")
                .font(.title2)
                .foregroundStyle(isThisPhone ? Color.accentColor : .secondary)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(label ?? "Unnamed device").font(.headline)
                    if isThisPhone {
                        Text("This phone")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                    }
                }
                Text(device.udid)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                ForEach(device.profiles) { profile in
                    Text(profile.isExpired ? "\(profile.name) — expired" : profile.name)
                        .font(.caption2)
                        .foregroundStyle(profile.isExpired ? .red : .secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .leading) {
            if !isThisPhone {
                Button("This Phone") { setThisDevice(device.udid) }.tint(.blue)
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Rename") { beginRename(device) }.tint(.orange)
        }
        .contextMenu {
            if !isThisPhone {
                Button("This is this phone", systemImage: "iphone") { setThisDevice(device.udid) }
            }
            Button("Rename…", systemImage: "pencil") { beginRename(device) }
            Button("Copy UDID", systemImage: "doc.on.doc") { UIPasteboard.general.string = device.udid }
        }
    }

    // MARK: - Actions

    private func reload() async {
        guard let dependencies else { return }
        profiles = (try? await dependencies.certificateVault.provisioningProfiles()) ?? []
    }

    private func saveTypedUDID() {
        guard let canonical = DeviceCoverage.canonicalUDID(from: udidText) else {
            udidError = "That doesn't look like a UDID — expected 8 characters, a dash, then 16 more (for example 00008140-000578A02143401C)."
            return
        }
        udidError = nil
        udidText = ""
        setThisDevice(canonical)
    }

    private func setThisDevice(_ udid: String) {
        DeviceSettings.thisDeviceUDID = udid
        thisUDID = udid
    }

    private func beginRename(_ device: DeviceCoverage.Device) {
        renameText = DeviceSettings.label(forUDID: device.udid) ?? ""
        renamingDevice = device
    }
}
