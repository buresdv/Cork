//
//  Fatal Error Types.swift
//  Cork
//
//  Created by David Bureš on 22.03.2023.
//

import Foundation
import SwiftUI

public enum DisplayableAlert: LocalizedError
{
    case generic(customMessage: String)
    
    case couldNotGetContentsOfPackageFolder(String), couldNotLoadAnyPackages(LocalizedError), couldNotLoadCertainPackage(String, URL, failureReason: String)
    case licenseCheckingFailedDueToAuthorizationComplexNotBeingEncodedProperly, licenseCheckingFailedDueToNoInternet, licenseCheckingFailedDueToTimeout, licenseCheckingFailedForOtherReason(localizedDescription: String)
    case tapLoadingFailedDueToTapParentLocation(localizedDescription: String), tapLoadingFailedDueToTapItself(localizedDescription: String)
    case customBrewExcutableGotDeleted
    case couldNotFindPackageUUIDInList
    case uninstallationNotPossibleDueToDependency(packageThatTheUserIsTryingToUninstall: BrewPackage, offendingDependencyProhibitingUninstallation: String), metadataFolderDoesNotExist, couldNotCreateCorkMetadataDirectory, couldNotCreateCorkMetadataFile, installedPackageHasNoVersions(corruptedPackageName: String, packageURL: URL), installedPackageIsNotAFolder(itemName: String, itemURL: URL), homePathNotSet, numberOfLoadedPackagesDoesNotMatchNumberOfPackageFolders, triedToThreatFolderContainingPackagesAsPackage(packageType: BrewPackage.PackageType)
    case couldNotObtainNotificationPermissions
    case couldNotRemoveTapDueToPackagesFromItStillBeingInstalled(tap: BrewTap, offendingPackages: [BrewPackage]?)
    case couldNotParseTopPackages(error: String)
    case receivedInvalidResponseFromBrew
    case topPackageArrayFilterCouldNotRetrieveAnyPackages
    case couldNotAssociateAnyPackageWithProvidedPackageUUID
    case couldNotFindPackageInParentDirectory
    case fatalPackageInstallationError(String)
    case fatalPackageUninstallationError(packageName: String, errorDetails: String)
    case couldNotSynchronizePackages(error: String)
    
    case couldNotDeleteCachedDownloads(error: String)
    
    case couldNotRemoveQuarantine(error: String)
    
    case couldNotConstructConsolidatedEnvironmentVariables(error: String)

    // MARK: - Brewfile exporting/importing

    case couldNotGetWorkingDirectory, couldNotDumpBrewfile(error: String), couldNotReadBrewfile(error: String)
    case couldNotGetBrewfileLocation, couldNotImportBrewfile, malformedBrewfile
    
    // MARK: - Package repair
    public enum SpirytusPackageRepairStep: Sendable
    {
        case couldNotDeleteBrokenExecutable(error: String)
        case couldNotMoveWorkingExecutableToApplicationsDirectory(error: String)
        case couldNotLinkExecutableInTheApplicationsDirectoryToCaskVersionFolder(error: String)
    }
    
    case couldNotCompleteSpirytusPackageRepair(SpirytusPackageRepairStep)
}
