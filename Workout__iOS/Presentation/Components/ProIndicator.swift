//
//  ProIndicator.swift
//  Workout__iOS
//

import SwiftUI

/// Small inline "Pro" chip. Opens the paywall. Hidden while entitlements load and once Pro is owned.
struct ProIndicator: View {
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}

    var body: some View {
        if !monetizationState.isLoading && !monetizationState.isPro {
            Button(action: presentPaywall) {
                ProChip()
                // The chip is small; the tap target is at least 44 pt.
                .frame(minWidth: ParkTheme.minTap, minHeight: ParkTheme.minTap)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Unlock Pro")
            .accessibilityIdentifier("open_paywall")
        }
    }
}

/// The look of the "Pro" chip without an action: a lock and "Pro" in a capsule.
/// Plans cards and rows show it on locked items; the row itself opens the item.
struct ProChip: View {
    /// A smaller chip for tight places, such as the bottom line of a program card.
    var isCompact = false

    var body: some View {
        HStack(spacing: isCompact ? 3 : 4) {
            Image(systemName: "lock.fill")
                .font(.caption2.weight(.bold))
                .imageScale(isCompact ? .small : .medium)
            Text("Pro")
                .font(ParkTheme.label(isCompact ? .caption : .footnote, weight: .bold))
        }
        .foregroundStyle(ParkTheme.text)
        .padding(.horizontal, isCompact ? 7 : 10)
        .padding(.vertical, isCompact ? 3 : 5)
        .background(ParkTheme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(ParkTheme.rule, lineWidth: 1))
    }
}

#Preview("Pro chip") {
    HStack {
        ProIndicator(monetizationState: MonetizationState(isLoading: false))
        ProIndicator(monetizationState: MonetizationState(isLoading: false))
            .padding(8)
            .background(ParkTheme.ground)
            .environment(\.colorScheme, .dark)
    }
    .padding()
    .background(ParkTheme.ground)
}
