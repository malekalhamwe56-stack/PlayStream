//
//  ConsoleSwitcherView.swift
//  PlayStream
//

import SwiftUI

/// The line under the title, so the sheet says how many consoles are saved.
enum ConsoleSwitcherSummary {
    static func countLabel(_ count: Int) -> String {
        switch count {
        case 0: return "No consoles saved"
        case 1: return "One console saved"
        case 2: return "Two consoles saved"
        default: return "\(count) consoles saved"
        }
    }
}

/// Picks which saved console the dashboard is about, and which one is pinned.
///
/// Tapping a console makes it the active one and returns to the dashboard. The
/// pin on a card keeps that console first in this list and makes it the console
/// the widget shows, and only one console is pinned at a time.
struct ConsoleSwitcherView: View {
    @EnvironmentObject private var consoleStore: ConsoleStore
    @Environment(\.dismiss) private var dismiss

    @State private var showingDiscovery = false
    @State private var editMode: EditMode = .inactive

    private let inspector = NetworkInspector()
    private let widgetStatus: ConsoleStatusWidgetStore

    init(widgetStatus: ConsoleStatusWidgetStore = AppServices.live.widgetStatus) {
        self.widgetStatus = widgetStatus
    }

    private var consoles: [ConsoleProfile] {
        consoleStore.orderedForSwitcher
    }

    var body: some View {
        ZStack {
            AppBackground()

            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                if consoles.isEmpty {
                    ScrollView {
                        EmptyStateCard(
                            icon: "rectangle.stack",
                            title: "No console saved",
                            message: "Find a console on your network, or add one by its address.",
                            actionTitle: "Add a console",
                            action: {
                                showingDiscovery = true
                            }
                        )
                        .padding(.horizontal, 20)
                        .padding(.top, 26)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    consoleList
                }

                Spacer(minLength: 0)

                addButton
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
            }
        }
        .sheet(isPresented: $showingDiscovery) {
            NavigationStack {
                ConsoleDiscoveryView()
            }
        }
    }

    /// The saved consoles in the order the player dragged them into. The pinned
    /// console is first whatever the drag does, so it is the one card that cannot
    /// be moved.
    private var consoleList: some View {
        List {
            ForEach(consoles) { console in
                ConsoleSwitcherCard(
                    console: console,
                    route: inspector.route(to: console.host),
                    isActive: console.id == consoleStore.lastActive?.id,
                    isPinned: console.id == consoleStore.pinnedID,
                    onSelect: {
                        select(console)
                    },
                    onTogglePin: {
                        togglePin(console)
                    }
                )
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .moveDisabled(console.id == consoleStore.pinnedID)
            }
            .onMove { source, destination in
                withAnimation(.easeInOut(duration: 0.25)) {
                    consoleStore.move(fromOffsets: source, toOffset: destination)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .environment(\.editMode, $editMode)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Choose a console")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-1.1)
                    .foregroundStyle(Palette.textPrimary)

                Text(ConsoleSwitcherSummary.countLabel(consoles.count))
                    .font(.system(size: 17))
                    .foregroundStyle(Palette.textSecondary)
            }

            Spacer(minLength: 8)

            if consoles.count > 1 {
                Button(editMode.isEditing ? "Done" : "Reorder") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        editMode = editMode.isEditing ? .inactive : .active
                    }
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .padding(.trailing, 2)
                .accessibilityLabel(
                    editMode.isEditing ? "Finish reordering" : "Reorder the consoles"
                )
            }

            GlassCircleButton(
                systemImage: "xmark",
                accessibilityLabel: "Close"
            ) {
                dismiss()
            }
        }
    }

    private var addButton: some View {
        Button {
            showingDiscovery = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                Text("Add a console")
            }
        }
        .buttonStyle(PrimaryActionButtonStyle())
    }

    /// Makes the console the one the dashboard is about, then returns to it.
    private func select(_ console: ConsoleProfile) {
        consoleStore.markActive(id: console.id)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        dismiss()
    }

    /// Pins a console, or unpins the one that has the pin. The pinned console
    /// is the one the widget shows, and it is shown as not checked until the
    /// dashboard checks it again.
    private func togglePin(_ console: ConsoleProfile) {
        let wasPinned = consoleStore.pinnedID == console.id
        consoleStore.togglePin(id: console.id)

        guard !wasPinned else { return }

        let route = inspector.route(to: console.host)
        widgetStatus.save(
            WidgetConsoleStatus(
                consoleName: console.name,
                consoleID: console.id,
                consoleModel: console.model.displayName,
                isReachable: false,
                routeLabel: route == .unknown ? "Route unknown" : route.title,
                isRemote: route == .remoteNetwork,
                roundTrip: nil,
                // Pinning names the console for the widget; it does not claim a
                // check, so the widget says "Not checked" until one runs.
                checkedAt: .distantPast
            )
        )
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

private struct ConsoleSwitcherCard: View {
    var console: ConsoleProfile
    var route: ConsoleRoute
    var isActive: Bool
    var isPinned: Bool
    var onSelect: () -> Void
    var onTogglePin: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            artwork

            VStack(alignment: .leading, spacing: 6) {
                Text(console.name)
                    .font(.system(size: 20, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text("\(console.model.displayName) · \(console.host)")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                HStack(spacing: 6) {
                    if route == .remoteNetwork {
                        Image(systemName: "globe")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.warning)
                        Text(route.title)
                            .foregroundStyle(Palette.warning)
                    } else {
                        Circle()
                            .fill(Palette.accent)
                            .frame(width: 7, height: 7)
                        Text(route == .unknown ? "Route unknown" : route.title)
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)

            VStack(spacing: 10) {
                Button(action: onTogglePin) {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isPinned ? Palette.accent : Palette.textTertiary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(isPinned ? Palette.accent.opacity(0.16) : Palette.well))
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isPinned ? Palette.accent.opacity(0.4) : Palette.border,
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPinned ? "Unpin \(console.name)" : "Pin \(console.name)")

                Button(action: onSelect) {
                    Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundStyle(isActive ? Palette.accent : Palette.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    isActive
                        ? "\(console.name) is shown on the dashboard"
                        : "Show \(console.name) on the dashboard"
                )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(isActive ? Palette.cardElevated : Palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    isActive ? Palette.accent.opacity(0.55) : Palette.border,
                    lineWidth: 1.2
                )
        )
    }

    /// No console artwork is stored, so the tile draws the console shape in the
    /// app's own style on a soft gradient rather than a product photograph.
    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Palette.cardElevated, Palette.well],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RadialGradient(
                colors: [Palette.accent.opacity(0.22), Color.clear],
                center: .center,
                startRadius: 2,
                endRadius: 40
            )
            Image(systemName: "rectangle.portrait.on.rectangle.portrait")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(Palette.textSecondary)

            if isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.accent)
                    .padding(5)
                    .background(Circle().fill(Palette.card))
                    .offset(x: 30, y: -30)
            }
        }
        .frame(width: 82, height: 82)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }
}

#Preview {
    ConsoleSwitcherView()
        .environmentObject(AppServices.live.consoles)
        .preferredColorScheme(.dark)
}
