//
//  Pin and Unpin Package.swift
//  Cork
//
//  Created by David Bureš - P on 05.12.2026.
//

import Foundation
import UniformTypeIdentifiers

public enum PinUnpinActionError: LocalizedError
{
    public enum PinActionError: LocalizedError
    {
        public enum ImplementedError: LocalizedError
        {
            case couldNotCreateFolder(at: URL, error: String)
            case noVersionsAvailable
            case couldNotDetermineWhichVersionToPin
            case couldNotCreatePinSymlink(error: String)
            case pathIsNotAnAppExecutable
        }

        case implemented(ImplementedError)
        case unimplemented(String)
    }

    public enum UnpinActionError: LocalizedError
    {
        public enum ImplementedError: LocalizedError
        {
            case couldNotDeleteFolder(at: URL, error: String)
            case couldNotDeterminePathsForUnpinning(error: String)
            case couldNotDeleteSymlink(error: String)
            case triedToDeleteSomethingThatWasNotSymlink(atSymlinkSource: URL)
        }

        case implemented(ImplementedError)
        case unimplemented(String)
    }
}

public enum PinUnpinAction
{
    case pin(package: BrewPackage, version: PinActionVersions)
    case unpin(package: BrewPackage)

    var package: BrewPackage
    {
        switch self
        {
        case .pin(let package, _), .unpin(let package):
            return package
        }
    }
}

public enum PinActionVersions
{
    case latest
    // case specific(_ version: String)
}

public extension BrewPackagesTracker
{
    /// Reimplementation of the pinning system
    func pinUnpinPackage(
        _ pinUnpinAction: PinUnpinAction
    ) async throws
    {
        appConstants.logger.debug("Will use Spirytus to pin/unpin")

        guard let dynamicPackage = switch pinUnpinAction.package.type
        {
        case .formula:
            self.successfullyLoadedFormulae.first(where: { $0.internalName == pinUnpinAction.package.internalName })
        case .cask:
            self.successfullyLoadedCasks.first(where: { $0.internalName == pinUnpinAction.package.internalName })
        } else
        {
            appConstants.logger.error("Could not retrieve dynamic package for pinning for \(pinUnpinAction.package.name(withPrecision: .precise))")

            return
        }

        guard let packageVersionsURL = dynamicPackage.url
        else
        {
            appConstants.logger.error("Expected a package URL for \(dynamicPackage.name(withPrecision: .precise)), but it was empty")

            throw PinUnpinActionError.PinActionError.implemented(.noVersionsAvailable)
        }

        switch pinUnpinAction
        {
        case .pin:
            /// First, create the required folder if needed
            do
            {
                try await createContainingFolderIfNeeded(forPackage: dynamicPackage)
            }
            catch let folderCreationError
            {
                appConstants.logger.error("Couldn't create folder for pinning: \(folderCreationError.localizedDescription)")
                
                throw PinUnpinActionError.PinActionError.implemented(.couldNotCreateFolder(at: dynamicPackage.type.expectedPinsPath, error: folderCreationError.localizedDescription))
            }

            let symlinkURLs: PinSymlinkPaths = try await getPathsForSymlinkCreation(forPackage: dynamicPackage, packageVersionsURL: packageVersionsURL)

            // Now we do the actual pin
            switch dynamicPackage.type
            {
            case .formula:

                do
                {
                    try FileManager.default.createSymbolicLink(
                        at: symlinkURLs.origin,
                        withDestinationURL: symlinkURLs.destination
                    )

                    self.updatePackageInPlace(dynamicPackage)
                    { modifiablePackage in
                        modifiablePackage.changePinnedStatus(to: .pinned)
                    }
                }
                catch let pinSymlinkCreationError
                {
                    appConstants.logger.error("Couldn't create symlink for formula: \(pinSymlinkCreationError.localizedDescription)")
                    
                    throw PinUnpinActionError.PinActionError.implemented(.couldNotCreatePinSymlink(error: pinSymlinkCreationError.localizedDescription))
                }

            case .cask:
                do
                {
                    try FileManager.default.createSymbolicLink(at: symlinkURLs.origin, withDestinationURL: symlinkURLs.destination)

                    self.updatePackageInPlace(dynamicPackage)
                    { modifiablePackage in
                        modifiablePackage.changePinnedStatus(to: .pinned)
                    }
                }
                catch let pinSymlinkCreationError
                {
                    appConstants.logger.error("Couldn't create symlink for cask: \(pinSymlinkCreationError.localizedDescription)")
                    
                    throw PinUnpinActionError.PinActionError.implemented(.couldNotCreatePinSymlink(error: pinSymlinkCreationError.localizedDescription))
                }
            }

        case .unpin:
            do
            {
                let symlinkPaths: PinSymlinkPaths = try await getPathsForSymlinkCreation(forPackage: dynamicPackage, packageVersionsURL: packageVersionsURL)

                do
                {
                    guard (symlinkPaths.origin.isSymlink() != nil) == true else
                    {
                        appConstants.logger.error("Tried to remove something that was not a symlink during unpinning at \(symlinkPaths.origin)")
                        
                        throw PinUnpinActionError.UnpinActionError.implemented(.triedToDeleteSomethingThatWasNotSymlink(atSymlinkSource: symlinkPaths.origin))
                    }
                    
                    try FileManager.default.removeItem(at: symlinkPaths.origin)
                    
                    self.updatePackageInPlace(dynamicPackage)
                    { modifiablePackage in
                        modifiablePackage.changePinnedStatus(to: .unpinned)
                    }
                }
                catch let symlinkRemovalError
                {
                    appConstants.logger.error("Couldn't remove symlink for pin - see if it was removed outside of Cork")
                    
                    // The symlink may have been removed by the user through the terminal - if it was, just remove the pin and don't even tell them
                    
                    if !FileManager.default.fileExists(atPath: symlinkPaths.origin.path) {
                        appConstants.logger.info("Symlink doesn't exist anymore, just remove the pin state")
                        
                        self.updatePackageInPlace(dynamicPackage)
                        { modifiablePackage in
                            modifiablePackage.changePinnedStatus(to: .unpinned)
                        }
                    }
                    else {
                        appConstants.logger.error("Symlink still exists, actual error")
                        
                        throw PinUnpinActionError.UnpinActionError.implemented(.couldNotDeleteSymlink(error: symlinkRemovalError.localizedDescription))
                    }
                }
            }
            catch let symlinkPathDiscoveryError
            {
                throw symlinkPathDiscoveryError
            }
            
            do {
                try await deleteContainingFolderIfNeeded(forPackage: dynamicPackage)
            } catch let folderDeletionError {
                appConstants.logger.error("Couldn't delete containing folder for pins: \(folderDeletionError.localizedDescription)")
                
                throw PinUnpinActionError.UnpinActionError.implemented(.couldNotDeleteFolder(at: dynamicPackage.type.expectedPinsPath, error: folderDeletionError.localizedDescription))
            }
        }
    }

    // MARK: - Version discovery

    /// Gets the version most relevant to the pin action
    ///
    /// # Discussion
    /// Workflow:
    /// - If there is only one version, get that version
    /// - If there are more than one, get the one with the newer install date
    private func discoverMostRelevantVersionForPinning(forDynamicPackage dynamicPackage: BrewPackage, versionPinningType: PinActionVersions) async -> String?
    {
        switch versionPinningType
        {
        case .latest:
            // There is no reason to guard against there being no versions at all, since packages with no versions get disqualified when they're being read on start

            if dynamicPackage.versions.count == 1, let theOneInstalledVersion = dynamicPackage.versions.first
            {
                /// There is only one version
                return theOneInstalledVersion
            }
            else
            {
                /// There are more versions, gotta see which one is more recent
                let versionsWithInstallDates: [(version: String, installDate: Date)] = await dynamicPackage.getInstallDateForInstalledVersions()

                return versionsWithInstallDates.max(by: { $0.installDate < $1.installDate })?.version
            }
            /*
             case .specific(let _):
             <#code#>
             }
             */
        }
    }

    // MARK: - File handling logic

    /// Create the containing folder for the passed package
    ///
    /// Homebrew expects the folder to be created on first pin of the corresponding package type
    private func createContainingFolderIfNeeded(forPackage package: BrewPackage) async throws
    {
        let folderForPackageType: URL = package.type.expectedPinsPath

        if !FileManager.default.fileExists(atPath: folderForPackageType.path)
        {
            appConstants.logger.debug("Formula pinning directory is missing - will create")
            try FileManager.default.createDirectory(at: folderForPackageType, withIntermediateDirectories: false)
        }
        else
        {
            appConstants.logger.debug("Formula pinning directory exists - nothing to do")
        }
    }

    /// Delete the containing folder for the passed package
    ///
    /// Homebrew expects the folder to be deleted on last unpin of the corresponding package type
    private func deleteContainingFolderIfNeeded(forPackage package: BrewPackage) async throws
    {
        let folderForPackageType: URL = package.type.expectedPinsPath

        let contentsOfPinsDirectory: [URL] = try FileManager.default.contentsOfDirectory(at: folderForPackageType, includingPropertiesForKeys: [.isSymbolicLinkKey], options: .skipsHiddenFiles)
        
        appConstants.logger.debug("Contents of pin directory: \(contentsOfPinsDirectory)")
        
        if contentsOfPinsDirectory.isEmpty
        {
            appConstants.logger.debug("There is nothing in the pinned folder - will delete the folder")
            try FileManager.default.removeItem(at: folderForPackageType)
        }
        else
        {
            appConstants.logger.debug("There are still things in the pinned folder - will not do anything")
        }
    }

    private func getPathsForSymlinkCreation(
        forPackage package: BrewPackage,
        packageVersionsURL: URL
    ) async throws(PinUnpinActionError.PinActionError) -> PinSymlinkPaths
    {
        guard let versionToPin: String = await discoverMostRelevantVersionForPinning(forDynamicPackage: package, versionPinningType: .latest)
        else
        {
            throw PinUnpinActionError.PinActionError.implemented(.couldNotDetermineWhichVersionToPin)
        }

        let pinSymlinkOrigin: URL = package.type.expectedPinsPath.appending(path: package.name(withPrecision: .precise))

        let pinSymlinkDestination: URL = packageVersionsURL.appending(path: versionToPin)

        appConstants.logger.debug("Determined symlink directories \(pinSymlinkOrigin, privacy: .public) -> \(pinSymlinkDestination, privacy: .public)")

        return .init(origin: pinSymlinkOrigin, destination: pinSymlinkDestination)
    }
}

private struct PinSymlinkPaths
{
    let origin: URL
    let destination: URL
}
