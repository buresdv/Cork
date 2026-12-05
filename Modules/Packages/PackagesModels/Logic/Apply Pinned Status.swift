//
//  Apply Pinned Status.swift
//  Cork
//
//  Created by David Bureš - P on 12.06.2025.
//

import CorkShared
import Foundation

enum PinnedStatusApplicationType
{
    case changePins(forNamesOfPinnedPackages: Set<String>)
    case clear(forPinnedTrackerOfPackageType: BrewPackage.PackageType)
}

extension BrewPackagesTracker
{
    @MainActor
    func applyPinnedStatus(
        pinnedStatusApplicationType: PinnedStatusApplicationType
    ) async
    {
        var newFormulae: BrewPackages = .init()
        var newCasks: BrewPackages = .init()

        if case .changePins(let namesOfPinnedPackages) = pinnedStatusApplicationType
        {
            /// Get only those loaded Formulae that have a corresponding elemet in the set of newly pinned packages = their pinned status changed
            let formulaeWithChangedPinnedStatus: Set<BrewPackage> = self.successfullyLoadedFormulae.filter
            { loadedFormula in
                namesOfPinnedPackages.contains(loadedFormula.name(withPrecision: .precise))
            }

            /// Get only those loaded Casks that have a corresponding elemet in the set of newly pinned packages = their pinned status changed
            let casksWithChangedPinnedStatus: Set<BrewPackage> = self.successfullyLoadedCasks.filter
            { loadedCask in
                namesOfPinnedPackages.contains(loadedCask.name(withPrecision: .precise))
            }

            if !formulaeWithChangedPinnedStatus.isEmpty
            {
                for formula in self.installedFormulae
                {
                    switch formula
                    {
                    case .success(var success):
                        if namesOfPinnedPackages.contains(success.name(withPrecision: .precise))
                        {
                            success.changePinnedStatus(to: .pinned)
                        }
                        else
                        {
                            success.changePinnedStatus(to: .unpinned)
                        }
                        newFormulae.insert(.success(success))
                    case .failure(let failure):
                        newFormulae.insert(.failure(failure))
                    }
                }

                self.installedFormulae = newFormulae
            }

            if !casksWithChangedPinnedStatus.isEmpty
            {
                for cask in self.installedCasks
                {
                    switch cask
                    {
                    case .success(var success):
                        if namesOfPinnedPackages.contains(success.name(withPrecision: .precise))
                        {
                            success.changePinnedStatus(to: .pinned)
                        }
                        else
                        {
                            success.changePinnedStatus(to: .unpinned)
                        }
                        newCasks.insert(.success(success))
                    case .failure(let failure):
                        newCasks.insert(.failure(failure))
                    }
                }

                self.installedCasks = newCasks
            }
        }

        if case .clear(let forPinnedTrackerOfPackageType) = pinnedStatusApplicationType
        {
            switch forPinnedTrackerOfPackageType
            {
            case .formula:
                for formula in self.installedFormulae
                {
                    switch formula
                    {
                    case .success(var success):
                        if success.isPinned
                        {
                            AppConstants.shared.logger.debug("Found last pinned formula in tracker: \(success.name(withPrecision: .precise))")
                            
                            success.changePinnedStatus(to: .unpinned)
                        }

                        newFormulae.insert(.success(success))
                    case .failure(let failure):
                        newFormulae.insert(.failure(failure))
                    }
                }

                self.installedFormulae = newFormulae
            case .cask:
                for cask in self.installedCasks
                {
                    switch cask
                    {
                    case .success(var success):
                        if success.isPinned == true
                        {
                            AppConstants.shared.logger.debug("Found last pinned cask in tracker: \(success.name(withPrecision: .precise))")
                            success.changePinnedStatus(to: .unpinned)
                        }

                        newCasks.insert(.success(success))
                    case .failure(let failure):
                        newCasks.insert(.failure(failure))
                    }
                }

                self.installedCasks = newCasks
            }
        }
    }
}
