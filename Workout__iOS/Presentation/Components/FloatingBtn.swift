//
//  FloatingBtn.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 14.12.2025.
//

import SwiftUI

/// Round add button: ink circle with a lime plus (dark: chalk circle with an ink plus).
struct FloatingBtn: View {
    var size: CGFloat = 60

    var body: some View {
        Image(systemName: "plus")
            .font(.title2.weight(.bold))
            .foregroundStyle(ParkTheme.inverseAccent)
            .frame(width: size, height: size)
            .background(ParkTheme.inverse, in: Circle())
            .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
    }
}

#Preview {
    HStack(spacing: 24) {
        FloatingBtn()
        FloatingBtn().environment(\.colorScheme, .dark)
    }
    .padding()
    .background(ParkTheme.ground)
}
