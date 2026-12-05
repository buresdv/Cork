//
//  Sidebar Context Menu.swift
//  Cork
//
//  Created by David Bureš - P on 22.04.2025.
//

import SwiftUI
import CorkShared
import Defaults
import CorkModels
import FactoryKit

struct SidebarContextMenu: View
{
    @InjectedObservable(\.appState) var appState: AppState
    @Environment(BrewPackagesTracker.self) var brewPackagesTracker: BrewPackagesTracker
    @InjectedObservable(\.outdatedPackagesTracker) var outdatedPackagesTracker: OutdatedPackagesTracker
    
    let package: BrewPackage
    
    var isPackageOutdated: Bool
    {
        if outdatedPackagesTracker.allDisplayableOutdatedPackages.contains(where: { $0.package.name(withPrecision: .precise) == package.name(withPrecision: .precise) })
        {
            return true
        }
        else
        {
            return false
        }
    }
    
    var body: some View
    {
        TagUntagButton(package: package)
        
        Divider()
        
        UpdatePackageButton(packageToUpdate: package)
        
        PinUnpinButton(package: package)
        
        #if DEBUG
        SpirytusPinUnpinButton(package: package)
        #endif

        Divider()

        UninstallPackageButton(package: package)

        PurgePackageButton(package: package)

        Divider()
        
        RevealPackageInFinderButton(package: package)
    }
}
