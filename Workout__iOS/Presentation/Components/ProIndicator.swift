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
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .font(.caption2.weight(.bold))
                    Text("Pro")
                        .font(ParkTheme.label(.footnote, weight: .bold))
                }
                .foregroundStyle(ParkTheme.text)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(ParkTheme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(ParkTheme.rule, lineWidth: 1))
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
