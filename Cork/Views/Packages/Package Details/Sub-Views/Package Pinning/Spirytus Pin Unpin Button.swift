//
//  Spirytus Pin Unpin Button.swift
//  Cork
//
//  Created by David Bureš - P on 05.12.2026.
//

import SwiftUI
import FactoryKit
import ButtonKit
import CorkModels

struct SpirytusPinUnpinButton: View
{
    @Environment(BrewPackagesTracker.self) var brewPackagesTracker: BrewPackagesTracker
    
    let package: BrewPackage
    
    var body: some View
    {
        if !package.isPinned
        {
            AsyncButton
            {
                try await brewPackagesTracker.pinUnpinPackage(
                    .pin(
                        package: package,
                        version: .latest)
                )
            } label: {
                Text("DEBUG: Pin with Spirytus")
            }
        } else {
            AsyncButton
            {
                try await brewPackagesTracker.pinUnpinPackage(
                    .unpin(package: package)
                )
            } label: {
                Text("DEBUG: Unpin with Spirytus")
            }
        }
        
    }
}
