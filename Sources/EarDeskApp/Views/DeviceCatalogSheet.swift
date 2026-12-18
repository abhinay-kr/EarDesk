import SwiftUI
import EarDeskCore

/// Searchable browser of all built-in supported brands & earphone models with instant Interactive Preview.
struct DeviceCatalogSheet: View {
    @Bindable var coordinator: EarphoneCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var searchText: String = ""
    @State private var selectedBrand: EarphoneBrand? = nil

    private var allProfiles: [EarphoneProfile] {
        coordinator.customProfiles + EarphoneCatalog.builtInProfiles
    }

    private var availableBrands: [EarphoneBrand] {
        let present = Set(allProfiles.map(\.brand))
        return EarphoneBrand.allCases.filter { present.contains($0) }
    }

    private var filteredProfiles: [EarphoneProfile] {
        allProfiles.filter { profile in
            let brandMatch = selectedBrand == nil || profile.brand == selectedBrand
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let textMatch = query.isEmpty
                || profile.modelName.lowercased().contains(query)
                || profile.brand.rawValue.lowercased().contains(query)
                || profile.protocolFamily.rawValue.lowercased().contains(query)
                || profile.driverSpec.lowercased().contains(query)
            return brandMatch && textMatch
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Supported Earphones & Drivers")
                        .font(.system(size: 16, weight: .bold))
                    Text("EarDesk natively detects \(allProfiles.count) models across \(availableBrands.count) brands — plus any standard Bluetooth earphone.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)

            // Search + Brand Filter Ribbon
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search iQOO, OnePlus, AirPods, Sony, Nothing, ANC…", text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        BrandFilterChip(title: "All Brands", isSelected: selectedBrand == nil) {
                            selectedBrand = nil
                        }
                        ForEach(availableBrands) { brand in
                            BrandFilterChip(title: brand.rawValue, isSelected: selectedBrand == brand) {
                                selectedBrand = brand
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)

            Divider()

            // Model Grid
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(filteredProfiles) { profile in
                        CatalogProfileCard(profile: profile) {
                            coordinator.launchPreview(for: profile)
                            dismiss()
                        }
                    }
                }
                .padding(18)
            }
        }
        .frame(width: 740, height: 580)
    }
}

private struct BrandFilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? .white : .primary.opacity(0.8))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct CatalogProfileCard: View {
    let profile: EarphoneProfile
    let onPreview: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                        .frame(width: 38, height: 38)
                    Image(systemName: profile.formFactor.sfSymbol)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(profile.modelName)
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)
                        if profile.isCustomProfile {
                            Text("Custom")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                    }
                    Text("\(profile.brand.rawValue) • \(profile.protocolFamily.rawValue)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }

            // Feature badges row
            HStack(spacing: 5) {
                if profile.supportsANC {
                    MiniTag(text: profile.ancDepthDB.map { "ANC \($0)dB" } ?? "ANC", tint: .blue)
                }
                if profile.supportsTransparency {
                    MiniTag(text: "Transparency", tint: .teal)
                }
                if profile.supportsLowLatencyMode {
                    MiniTag(text: profile.lowLatencyMS.map { "\($0)ms" } ?? "Game", tint: .orange)
                }
                if !profile.eqPresets.isEmpty {
                    MiniTag(text: "\(profile.eqPresets.count) EQ", tint: .purple)
                }
                Spacer()
            }

            HStack {
                Text(profile.driverSpec)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                Spacer()
                Button("Preview", action: onPreview)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding(13)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }
}

private struct MiniTag: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(tint.opacity(0.12), in: Capsule())
    }
}
