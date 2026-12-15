//
//  Loading Errors Box.swift
//  Cork
//
//  Created by David Bureš - P on 16.01.2025.
//

import SwiftUI
import CorkModels
import CorkShared

struct LoadingErrorsBox: View
{
    
    @Environment(BrewPackagesTracker.self) var brewPackagesTracker: BrewPackagesTracker
    
    @State private var isFormulaeGroupExpanded: Bool = false
    @State private var isCasksGroupExpanded: Bool = false
    
    var body: some View
    {
        if !brewPackagesTracker.unsuccessfullyLoadedFormulaeErrors.isEmpty
        {
            GroupBoxHeadlineGroupWithArbitraryImageAndContent(image: BrewPackage.PackageType.formula.iconForFailures)
            {
                VStack(alignment: .leading, spacing: 5)
                {
                    Text("start-page.unloaded-formulae.count-\(brewPackagesTracker.unsuccessfullyLoadedFormulaeErrors.count)")
                        .font(.headline)
                    
                    DisclosureGroup(isExpanded: $isFormulaeGroupExpanded)
                    {
                        List(brewPackagesTracker.unsuccessfullyLoadedFormulaeErrors)
                        { error in
                            BrokenPackageListRow(error: error, packageType: .formula)
                        }
                        .listStyle(.bordered(alternatesRowBackgrounds: true))
                    } label: {
                        Text(isFormulaeGroupExpanded ? "action.hide" : "action.show")
                    }
                    .betterDisclosureGroupStyle()
                }
            }
        }
        
        if !brewPackagesTracker.unsuccessfullyLoadedCasksErrors.isEmpty
        {
            GroupBoxHeadlineGroupWithArbitraryImageAndContent(image: BrewPackage.PackageType.cask.iconForFailures)
            {
                VStack(alignment: .leading, spacing: 5)
                {
                    Text("start-page.unloaded-casks.count-\(brewPackagesTracker.unsuccessfullyLoadedCasksErrors.count)")
                        .font(.headline)
                    
                    DisclosureGroup(isExpanded: $isCasksGroupExpanded)
                    {
                        List(brewPackagesTracker.unsuccessfullyLoadedCasksErrors)
                        { error in
                            BrokenPackageListRow(error: error, packageType: .cask)
                        }
                        .listStyle(.bordered(alternatesRowBackgrounds: true))
                    } label: {
                        Text(isCasksGroupExpanded ? "action.hide" : "action.show")
                    }
                    .betterDisclosureGroupStyle()
                }
            }
        }
    }
}
