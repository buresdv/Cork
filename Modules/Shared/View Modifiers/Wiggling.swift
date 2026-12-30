//
//  Wiggling.swift
//  CorkShared
//
//  Created by David Bureš - P on 30.12.2026.
//

import Foundation
import SwiftUI

public struct WigglingViewModifier: ViewModifier
{
    @State private var isWiggling: Bool = false

    public func body(content: Content) -> some View
    {
        content
            .offset(y: isWiggling ? -4 : 0)
            .onAppear
            {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true))
                {
                    isWiggling = true
                }
            }
            .onDisappear
            {
                isWiggling = false
            }
    }
}

public extension View
{
    func wiggling() -> some View
    {
        modifier(WigglingViewModifier())
    }
}
