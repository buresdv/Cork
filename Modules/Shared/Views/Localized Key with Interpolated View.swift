//
//  Localized Key with Interpolated View.swift
//  CorkShared
//
//  Created by David Bureš - P on 25.12.2026.
//

import SwiftUI

@MainActor
public struct LocalizedTextWithInterpolatedView<Content: View>: View
{
    public let localizationKey: LocalizedStringResource
    
    @ViewBuilder
    public var interpolatedView: Content
    
    private let splitMessage: [String]

    public init(
        localizationKey: LocalizedStringResource,
        @ViewBuilder interpolatedView: () -> Content
    )
    {
        self.localizationKey = localizationKey
        self.interpolatedView = interpolatedView()
        self.splitMessage = String(localized: localizationKey).components(separatedBy: "%@")
    }

    @ViewBuilder
    public var body: some View
    {
        if splitMessage.count == 2
        {
            HStack(alignment: .firstTextBaseline, spacing: 0)
            {
                Text(verbatim: splitMessage[0])

                interpolatedView

                Text(verbatim: splitMessage[1])
            }
        }
        else
        {
            Text("INTERPOLATION FAILED: WRONG NUMBER OF COMPONENTS")
        }
    }
}
