//
//  Broken Package List Row.swift
//  Cork
//
//  Created by David Bureš - P on 18.01.2025.
//

import SwiftUI
import CorkShared
import CorkModels
import FactoryKit

struct BrokenPackageListRow: View
{
    @Environment(\.openWindow) var openWindow: OpenWindowAction
    @Environment(BrewPackagesTracker.self) var brewPackagesTracker: BrewPackagesTracker
    
    @InjectedObservable(\.appState) var appState: AppState
    
    let error: BrewPackage.PackageLoadingError
    let packageType: BrewPackage.PackageType
    
    @State private var packageRemanantURL: URL?
    
    var body: some View
    {
        HStack(alignment: .center) {
            Text(error.localizedDescription)
            
            Spacer()
            
            fixPackageButton
        }
        .confirmationDialog("action.package-remanants.remove-remnant-of-package-\(packageRemanantURL?.packageNameFromURL() ?? "").confirmation.title", item: $packageRemanantURL)
        { remnantURL in
            Button
            {
                remnantURL.revealInFinder(.openParentDirectoryAndHighlightTarget)
            } label: {
                Text("action.package-remnants.reveal-remnant-in-finder")
            }
            
            Button(role: .destructive)
            {
                do
                {
                    try FileManager.default.removeItem(at: remnantURL)
                    
                    switch packageType {
                    case .formula:
                        brewPackagesTracker.installedFormulae.remove(.failure(error))
                    case .cask:
                        brewPackagesTracker.installedCasks.remove(.failure(error))
                    }
                } catch let remnantRemovalError {
                    appState.showAlert(errorToShow: .fatalPackageUninstallationError(packageName: remnantURL.packageNameFromURL(), errorDetails: remnantRemovalError.localizedDescription))
                }
            } label: {
                Text("action.package-remnants.remove-remnant")
            }
            .keyboardShortcut(.defaultAction)

            Button(role: .cancel) {
                packageRemanantURL = nil
            } label: {
                Text("action.cancel")
            }
            .keyboardShortcut(.cancelAction)
        } message: { remnantURL in
            Text("action.package-remnants.remove-remnant.explanation")
        }

    }
    
    @ViewBuilder
    var fixPackageButton: some View
    {
        switch self.error
        {
        case .triedToThreatFolderContainingPackagesAsPackage:
            ReinstallHomebrewButton()

        case .couldNotReadContentsOfParentFolder(let failureReason, _):
            inspectErrorButton(errorText: failureReason)
            
        case .failedWhileReadingContentsOfPackageFolder(_, let reportedError):
            inspectErrorButton(errorText: reportedError)
            
        case .failedWhileTryingToDetermineIntentionalInstallation(_, let associatedIntentionalDiscoveryError):
            inspectErrorButton(errorText: associatedIntentionalDiscoveryError.localizedDescription)
            
        case .packageDoesNotHaveAnyVersionsInstalled(let packageURL):
            reinstallPackageOrRemoveRemnant(packageURL: packageURL)
            
        case .packageIsNotAFolder(let string, _):
            inspectErrorButton(errorText: string)
            
        case .numberOLoadedPackagesDosNotMatchNumberOfPackageFolders:
            EmptyView()
        case .packageGotBrokenDuringUpdating(let packageURL):
            reinstallPackageOrRemoveRemnant(packageURL: packageURL)
        }
    }
    
    @ViewBuilder
    func inspectErrorButton(errorText: String) -> some View
    {
        Button {
            AppConstants.shared.logger.info("Clicked Inspect")
            
            openWindow(id: .errorInspectorWindowID, value: errorText)
        } label: {
            Text("action.inspect-error")
        }

    }
    
    @ViewBuilder
    func showReinstallSheetButton(packageNameToReinstall: String, packageURL: URL) -> some View
    {
        Button
        {
            appState.showSheet(ofType: .corruptedPackageFix(
                corruptedPackage: .init(
                    name: packageNameToReinstall,
                    url: packageURL
                ))
            )
        } label: {
            Text("action.reinstall-package")
        }
    }
    
    @ViewBuilder
    func removePackageRemnantButton(packageURL: URL) -> some View
    {
        Button
        {
            packageRemanantURL = packageURL
        } label: {
            Text("action.package-remnants.remove-remnant")
        }
    }
    
    @ViewBuilder
    func reinstallPackageOrRemoveRemnant(packageURL: URL) -> some View
    {
        Menu("action.reinstall-package") {
            
            removePackageRemnantButton(packageURL: packageURL)

        } primaryAction: {
            appState.showSheet(ofType: .corruptedPackageFix(
                corruptedPackage: .init(
                    name: packageURL.packageNameFromURL(),
                    url: packageURL
                ))
            )
        }
    }
}
