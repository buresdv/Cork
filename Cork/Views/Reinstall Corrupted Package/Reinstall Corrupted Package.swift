//
//  Reinstall Package.swift
//  Cork
//
//  Created by David Bureš on 04.04.2023.
//

import ApplicationInspector
import CorkModels
import CorkShared
import CorkTerminalFunctions
import FactoryKit
import Foundation
import SwiftUI

struct ReinstallCorruptedPackageView: View
{
    @Observable
    class ReinstallProgressTracker: CancellableTerminalProcessManager, @MainActor TerminalOutputStreamable
    {
        @Injected(\.appConstants) @ObservationIgnored var appConstants

        let corruptedPackage: CorruptedPackage

        var outputs: [CorkTerminalFunctions.TerminalOutput]

        var isStreamedOutputExpanded: Bool = false

        var corruptedPackageReinstallationStage: PackageReinstallationStage

        public init(corruptedPackage: CorruptedPackage)
        {
            self.outputs = .init()
            self.isStreamedOutputExpanded = false
            self.corruptedPackage = corruptedPackage
            self.corruptedPackageReinstallationStage = .lookingForPotentialRemnants

            super.init()
        }

        enum CaskRemnantRemovalResult
        {
            case remnantRelinked
            case remnantRemoved
        }

        enum CaskRemnantDiscoveryError: LocalizedError
        {
            case couldNotReadFolder(URL, error: String)
            case moreThanOnePotentialRemnant(remnants: [URL])
            case remnantIsActuallyAWorkingApp(Application)

            var errorDescription: String?
            {
                switch self
                {
                case .couldNotReadFolder(let url, let error):
                    "Could not read folder at \(url): \(error)"
                case .moreThanOnePotentialRemnant(let remnants):
                    "More than one potential remnant in the Applications directory: \(remnants)"
                case .remnantIsActuallyAWorkingApp(let application):
                    "Remnant at \(application.url) is actually a working app"
                }
            }
        }

        enum CaskExecutableDiscoveryError: LocalizedError
        {
            case packageIsNotCask
            case couldNotReadFolder(URL, error: String)
            case nothingInVersionsFolder
            case tooManyVersionsInPackageFolder
            case tooManyFilesInVersionsFolder
            case expectedExecutableIsNotAnExecutable

            var errorDescription: String?
            {
                switch self
                {
                case .packageIsNotCask:
                    "Package is not a Cask"
                case .couldNotReadFolder(let url, let error):
                    "Could not read folder at \(url): \(error)"
                case .nothingInVersionsFolder:
                    "Versions folder for this Cask is empty"
                case .tooManyVersionsInPackageFolder:
                    "There are too many versions in the package folder for this Cask"
                case .tooManyFilesInVersionsFolder:
                    "There are too many files in the Versions folder of this Cask"
                case .expectedExecutableIsNotAnExecutable:
                    "Expected to read an .app, but it's something else"
                }
            }
        }

        /// Search through the Cask folder to see if there are any unlinked executables
        private
        func lookForUnlinkedCaskExecutablesInItsCaskDirectory(caskURL: URL) throws(CaskExecutableDiscoveryError) -> URL?
        {
            guard corruptedPackage.url.packageType == .cask
            else
            {
                appConstants.logger.info("Corrupted package \(self.corruptedPackage.name) is not a cask - will not try to look for any remnants")
                throw .packageIsNotCask
            }

            do
            {
                let contentsOfPackageFolder: [URL] = try FileManager.default.contentsOfDirectory(at: corruptedPackage.url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])

                guard !contentsOfPackageFolder.isEmpty
                else
                {
                    appConstants.logger.info("There is nothing in the package folder - skip")

                    return nil
                }

                guard contentsOfPackageFolder.count == 1, let versionFolder: URL = contentsOfPackageFolder.first
                else
                {
                    throw CaskExecutableDiscoveryError.tooManyVersionsInPackageFolder
                }

                /// This gives us the actual executable
                let contentsOfVersionFolder: [URL] = try FileManager.default.contentsOfDirectory(at: versionFolder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])

                /// Make sure there is actually just an executable in there
                guard contentsOfVersionFolder.count == 1, let potentialExecutable: URL = contentsOfVersionFolder.first
                else
                {
                    throw CaskExecutableDiscoveryError.tooManyFilesInVersionsFolder
                }

                /// Make sure that it's not a symlink - if it is, the Cask is actually linked and we shouldn't delete anything
                guard let isSymlink = potentialExecutable.isSymlink(), !isSymlink
                else
                {
                    throw CaskExecutableDiscoveryError.expectedExecutableIsNotAnExecutable
                }

                /// Make sure this is actually an `.app`
                guard potentialExecutable.pathExtension == "app"
                else
                {
                    throw CaskExecutableDiscoveryError.expectedExecutableIsNotAnExecutable
                }

                return potentialExecutable
            }
            catch let packageFolderReadingError
            {
                throw .couldNotReadFolder(caskURL, error: packageFolderReadingError.localizedDescription)
            }
        }

        /// If applicable, try to remove any potentially blocking broken applications in the `Applications` folder
        private
        func lookForBlockingRemnantInApplicationsDirectory(discoveredCaskExecutable: URL) throws(CaskRemnantDiscoveryError) -> URL?
        {
            guard corruptedPackage.url.packageType == .cask
            else
            {
                appConstants.logger.info("Corrupted package \(self.corruptedPackage.name) is not a cask - will not try to look for any remnants")
                return nil
            }

            /// Now let's see if it is in the Applications directory
            do
            {
                let contentsOfApplicationsFolder: [URL] = try FileManager.default.contentsOfDirectory(at: .applicationDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])

                let foundPotentialAppsInApplicationsFolder: [URL] = contentsOfApplicationsFolder.filter { $0.lastPathComponent == discoveredCaskExecutable.lastPathComponent }

                if foundPotentialAppsInApplicationsFolder.count == 1, let foundAppInApplicationsFolder = foundPotentialAppsInApplicationsFolder.first
                { /// Only one candidate available - proceed
                    print(foundAppInApplicationsFolder)

                    /// This is counter-intuitive: if the parsing of the remnant suceeds, it means there is a functioning app there and not a broken one
                    /// We should only tell the user about broken apps, and if it's actually a working app, it means we probably got the wrong app, therefore a successful parse is actually wrong
                    do
                    {
                        let parsedApp: Application = try .init(from: foundAppInApplicationsFolder)

                        appConstants.logger.info("Remnant at \(foundAppInApplicationsFolder) is actually a working app")

                        throw CaskRemnantDiscoveryError.remnantIsActuallyAWorkingApp(parsedApp)
                    }
                    catch let remnantParsingError
                    {
                        appConstants.logger.info("Parsing of remnant at \(foundAppInApplicationsFolder) failed as expected")

                        return foundAppInApplicationsFolder
                    }
                }
                else if foundPotentialAppsInApplicationsFolder.isEmpty
                {
                    appConstants.logger.info("There are no potential remnants in the Applications folder - will not clean anything up")

                    return nil
                }
                else
                { /// Multiple candidates available - error out
                    appConstants.logger.error("Too many remnants: \(foundPotentialAppsInApplicationsFolder)")

                    throw CaskRemnantDiscoveryError.moreThanOnePotentialRemnant(remnants: foundPotentialAppsInApplicationsFolder)
                }
            }
            catch let applicationsDirectoryReadingError
            {
                throw CaskRemnantDiscoveryError.couldNotReadFolder(.applicationDirectory, error: applicationsDirectoryReadingError.localizedDescription)
            }
        }

        func checkIfRemnantRemovalConfirmationIsNeededAndReturnPotentialRemnantIfFound() -> PackageReinstallationStage.RemnantDiscoveryResult?
        {
            if let executableLocationForCask: URL = try? lookForUnlinkedCaskExecutablesInItsCaskDirectory(caskURL: self.corruptedPackage.url)
            {
                do
                {
                    let remnantDiscoveryResult: URL? = try self.lookForBlockingRemnantInApplicationsDirectory(discoveredCaskExecutable: executableLocationForCask)

                    if let remnantDiscoveryResult
                    {
                        return .remnantIsActuallyBrokenAsExpected(url: remnantDiscoveryResult, unlinkedExecutableInVersionFolder: executableLocationForCask)
                    }
                    else
                    {
                        return nil
                    }
                }
                catch let remnantDiscoveryError
                {
                    if case .remnantIsActuallyAWorkingApp(let application) = remnantDiscoveryError
                    {
                        return .remnantIsAWorkingAppSoWeProbablyGotTheWrongExecutable(app: application)
                    }
                    else
                    {
                        return nil
                    }
                }
            }
            else
            {
                return nil
            }
        }

        @MainActor fileprivate func solveRemnant(
            resolutionType: RemnantRemovalPermissionsView_BrokenRemnantFound.RemnantResolution,
            unlinkedExecutableURL: URL,
            brokenExecutableInApplicationFolderURL: URL
        )
        {
            let appState: AppState = Container.shared.appState.resolve()

            // TODO: Make this work better
            /// /opt/homebrew/Caskroom/pangolin/0.11.0.upgrading/
            let caskVersionURL: URL = unlinkedExecutableURL.deletingLastPathComponent()

            /// Pangolin.app
            let unlinkedExecutableName: String = unlinkedExecutableURL.lastPathComponent

            /// 0.11.0.upgrading
            let caskVersionName: String = caskVersionURL.lastPathComponent

            /// pangolin
            let caskName: String = unlinkedExecutableURL.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent
            
            /// /Applications/Pangolin.app
            let destinationForUnlinkedExecutableInApplicationsDirectory: URL = URL.applicationDirectory.appending(component: unlinkedExecutableName)
            
            /// The complete URL to the Cask version.
            ///
            /// Returns the fixed URL (`/opt/homebrew/Caskroom/pangolin/0.11.0.upgrading` -> `/opt/homebrew/Caskroom/pangolin/0.11.0`)
            let caskVersionURLWithUpgradingSuffixRemoved: URL = {
                var mutableCaskVersionURL = caskVersionURL

                /// Remove the old version name component
                mutableCaskVersionURL.deleteLastPathComponent()

                /// Add the version component back, but without the ".upgrading" suffix
                return mutableCaskVersionURL.appending(path: caskVersionName.dropLast(".upgrading".count))
            }()

            switch resolutionType
            {
            case .deleteRemnantAndReinstall:
                appConstants.logger.info("Broken remnant path: \(brokenExecutableInApplicationFolderURL.path())")

                do
                {
                    try FileManager.default.removeItem(at: brokenExecutableInApplicationFolderURL)
                    
                    self.corruptedPackageReinstallationStage = .installing
                    
                } catch let remnantRemovalError {
                    appState.showAlert(errorToShow: .couldNotCompleteSpirytusPackageRepair(.couldNotDeleteBrokenExecutable(error: remnantRemovalError.localizedDescription)))
                }
                
            case .reinstallWithoutRemnantRemoval:
                self.corruptedPackageReinstallationStage = .installing

            case .deleteRemnantAndRelinkExistingExecutable:
                appConstants.logger.info("""
                0. Delete \(brokenExecutableInApplicationFolderURL.path())
                1. Move \(unlinkedExecutableURL.path()) to \(URL.applicationDirectory.appending(component: unlinkedExecutableName))
                2. Symlink \(URL.applicationDirectory.appendingPathComponent(unlinkedExecutableName, conformingTo: .application)) to \(unlinkedExecutableURL.deletingLastPathComponent())
                3. Rename \(caskVersionURL) to \(caskVersionURLWithUpgradingSuffixRemoved) if needed
                """)

                do
                {
                    try FileManager.default.removeItem(at: brokenExecutableInApplicationFolderURL)

                    appConstants.logger.info("[0] Successfully deleted broken executable at \(brokenExecutableInApplicationFolderURL.path(), privacy: .public)")

                    do
                    {
                        try FileManager.default.moveItem(at: unlinkedExecutableURL, to: destinationForUnlinkedExecutableInApplicationsDirectory)
                        
                        appConstants.logger.info("[1] Successfully moved working executable to \(destinationForUnlinkedExecutableInApplicationsDirectory.path(), privacy: .public)")
                        
                        do
                        {
                            try FileManager.default.createSymbolicLink(at: caskVersionURL.appending(component: unlinkedExecutableName), withDestinationURL: destinationForUnlinkedExecutableInApplicationsDirectory)
                            
                            appConstants.logger.info("[2] Successfully linked executable at \(destinationForUnlinkedExecutableInApplicationsDirectory) to its Cask version folder (\(caskVersionURL)")
                            
                            if caskVersionName.hasSuffix(".upgrading")
                            {
                                appConstants.logger.info("Will need to rename the folder to get it unstuck")
                                
                                do
                                {
                                    try FileManager.default.moveItem(at: caskVersionURL, to: caskVersionURLWithUpgradingSuffixRemoved)
                                    
                                    appConstants.logger.info("[3] Successfully renamed the Cask version folder")
                                    
                                    self.corruptedPackageReinstallationStage = .finished
                                    
                                } catch let caskVersionRenamingError {
                                    appConstants.logger.error("Couldn't fix the name of the Cask version from \(caskVersionURL) to \(caskVersionURLWithUpgradingSuffixRemoved): \(caskVersionRenamingError)")
                                }
                            }
                            else
                            {
                                appConstants.logger.info("\(caskVersionName) has no .upgrading suffix, won't have to rename anything")
                                
                                self.corruptedPackageReinstallationStage = .finished
                            }
                            
                        } catch let caskToExecutableSymlinkingError {
                            appConstants.logger.error("Couldn't link the executable in the Applications directory (\(destinationForUnlinkedExecutableInApplicationsDirectory) to its Cask version folder (\(caskVersionURL): \(caskToExecutableSymlinkingError.localizedDescription)")
                            
                            appState.showAlert(errorToShow: .couldNotCompleteSpirytusPackageRepair(.couldNotLinkExecutableInTheApplicationsDirectoryToCaskVersionFolder(error: caskToExecutableSymlinkingError.localizedDescription)))
                        }
                    }
                    catch let unlinkedExecutableMoveError
                    {
                        appConstants.logger.error("Couldn't copy the unlinked executable to the Applications directory (expected to end up at \(destinationForUnlinkedExecutableInApplicationsDirectory): \(unlinkedExecutableMoveError.localizedDescription)")
                        
                        appState.showAlert(errorToShow: .couldNotCompleteSpirytusPackageRepair(.couldNotMoveWorkingExecutableToApplicationsDirectory(error: unlinkedExecutableMoveError.localizedDescription)))
                    }
                }
                catch let brokenExecutableDeletionError
                {
                    appConstants.logger.error("Couldn't delete broken executable at \(brokenExecutableInApplicationFolderURL.path(), privacy: .public): \(brokenExecutableDeletionError.localizedDescription)")

                    appState.showAlert(errorToShow: .couldNotCompleteSpirytusPackageRepair(.couldNotDeleteBrokenExecutable(error: brokenExecutableDeletionError.localizedDescription)))
                }
            }
        }

        @MainActor
        func reinstallPackage(packageToReinstall: CorruptedPackage) async
        {
            let (stream, process): (AsyncStream<TerminalOutput>, Process) = await shell(AppConstants.shared.brewExecutablePath, ["reinstall", packageToReinstall.name])

            managedProcess = process

            var consolidatedErrors: [TerminalOutput] = .init()

            for await output in stream
            {
                self.insertOutput(output)

                switch output
                {
                case .standardOutput(let terminalOutputLine):
                    appConstants.logger.info("Reinstall process output: \(terminalOutputLine)")
                case .standardError(let terminalOutputLine):
                    let ignoredOutputs: [String] = [
                        "Fetching downloads",
                        "Installing"
                    ]
                    
                    if !terminalOutputLine.containsElementFromArray(ignoredOutputs)
                    {
                        consolidatedErrors.append(.standardError(terminalOutputLine))
                    }
                }
            }

            if consolidatedErrors.isEmpty
            {
                self.corruptedPackageReinstallationStage = .finished
            }
            else
            {
                self.corruptedPackageReinstallationStage = .failed(outputs: consolidatedErrors)
            }
        }
    }

    @Environment(\.dismiss) var dismiss: DismissAction

    @InjectedObservable(\.appState) var appState: AppState
    @Environment(BrewPackagesTracker.self) var brewPackagesTracker: BrewPackagesTracker
    @InjectedObservable(\.cachedDownloadsTracker) var cachedDownloadsTracker: CachedDownloadsTracker

    let corruptedPackageToReinstall: CorruptedPackage

    @State private var reinstallProgressTracker: ReinstallProgressTracker

    init(corruptedPackageToReinstall: CorruptedPackage)
    {
        self.corruptedPackageToReinstall = corruptedPackageToReinstall
        _reinstallProgressTracker = State(initialValue: .init(corruptedPackage: corruptedPackageToReinstall))
    }

    var body: some View
    {
        NavigationStack
        {
            switch reinstallProgressTracker.corruptedPackageReinstallationStage
            {
            case .lookingForPotentialRemnants:
                ProgressView("repair-package.looking-for-remnant-for-\(corruptedPackageToReinstall.name)")
                    .task
                    {
                        /// Check if there are any remnants
                        if let remnantDiscoveryResult: PackageReinstallationStage.RemnantDiscoveryResult = reinstallProgressTracker.checkIfRemnantRemovalConfirmationIsNeededAndReturnPotentialRemnantIfFound()
                        {
                            reinstallProgressTracker.corruptedPackageReinstallationStage = .askingForRemnantRemovalPermission(remnantDiscoveryResult: remnantDiscoveryResult)
                        }
                        else
                        {
                            reinstallProgressTracker.corruptedPackageReinstallationStage = .installing
                        }
                    }
            case .askingForRemnantRemovalPermission(let remnantDiscoveryResult):

                /// Where the remnant is located in the Applications folder
                let remnantURL: URL = switch remnantDiscoveryResult
                {
                case .remnantIsActuallyBrokenAsExpected(let remnantURL, _):
                    remnantURL
                case .remnantIsAWorkingAppSoWeProbablyGotTheWrongExecutable(let workingApp):
                    workingApp.url
                }

                VStack(alignment: .leading, spacing: 7)
                {
                    switch remnantDiscoveryResult
                    {
                    case .remnantIsActuallyBrokenAsExpected(let remnantURL, let unlinkedCaskExecutableURL):
                        RemnantRemovalPermissionsView_BrokenRemnantFound(brokenRemnantURL: remnantURL, unlinkedCaskExecutableURL: unlinkedCaskExecutableURL)
                    case .remnantIsAWorkingAppSoWeProbablyGotTheWrongExecutable(let workingApp):
                        RemnantRemovalPermissionsView_WorkingApplicationFound(workingApplication: workingApp, parentDismiss: dismiss)
                    }
                }
                .toolbar
                {
                    ToolbarItem(placement: .automatic)
                    {
                        Button
                        {
                            remnantURL.revealInFinder(.openParentDirectoryAndHighlightTarget)

                        } label: {
                            Text("repair-package.remnant.reveal-in-finder")
                        }
                    }

                    ToolbarItem(placement: .cancellationAction)
                    {
                        Button(role: .cancel)
                        {
                            dismiss()
                        } label: {
                            Text("action.cancel")
                        }
                    }
                }
                .padding()
                .navigationTitle("repair-package.remnant-removal-permission-sheet.title")
                .environment(reinstallProgressTracker)

            case .installing:
                ProgressView
                {
                    VStack(alignment: .leading)
                    {
                        Text("repair-package.repair-process-\(corruptedPackageToReinstall.name)")

                        SubtitleText(text: "repair-package.repair-length.explanation")

                        reinstallProgressTracker.streamedOutputsDisplay
                    }
                }
                .progressViewStyle(.linear)
                .padding()
                .toolbar
                {
                    ToolbarItem(placement: .cancellationAction)
                    {
                        Button
                        {
                            dismiss()
                        } label: {
                            Text("action.cancel")
                        }
                    }
                }
                .task
                {
                    await reinstallProgressTracker.reinstallPackage(packageToReinstall: corruptedPackageToReinstall)
                }

            case .finished:
                DisappearableSheet
                {
                    ComplexWithImage(image: .init(systemName: "checkmark.seal"))
                    {
                        HeadlineWithSubheadline(
                            headline: "repair-package.repairing-finished.headline-\(corruptedPackageToReinstall.name)",
                            subheadline: "repair-package.repairing-finished.subheadline",
                            alignment: .leading
                        )
                    }
                    .task
                    {
                        await brewPackagesTracker.synchronizeInstalledPackages()
                    }
                }
                .padding()
                .fixedSize()
                .onDisappear
                {
                    Task
                    {
                        await brewPackagesTracker.synchronizeInstalledPackages()
                    }
                }
            case .failed(let errorOutputs):
                ComplexWithImage(image: .init(systemName: "info.circle.text.page"))
                {
                    HeadlineWithArbitraryContent(headline: "repair-package.repairing-finished-with-errors.headline-\(corruptedPackageToReinstall.name)")
                    {
                        Text("repair-package.repairing-finished-with-errors.body")
                        
                        errorOutputs.outputView
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button
                            {
                                dismiss()
                            } label: {
                                Text("action.close")
                            }

                        }
                        
                        ToolbarItem(placement: .automatic)
                        {
                            Button
                            {
                                reinstallProgressTracker.corruptedPackageReinstallationStage = .lookingForPotentialRemnants
                            } label: {
                                Text("action.try-again")
                            }

                        }
                    }
                }
                .padding()
            }
        }
    }
}

private struct RemnantRemovalPermissionsView_BrokenRemnantFound: View
{
    enum RemnantResolution: Identifiable, Hashable, CaseIterable
    {
        var id: Self
        {
            return self
        }

        case deleteRemnantAndRelinkExistingExecutable
        case deleteRemnantAndReinstall
        case reinstallWithoutRemnantRemoval

        var label: LocalizedStringKey
        {
            switch self
            {
            case .deleteRemnantAndRelinkExistingExecutable:
                return "repair-package.remnant-removal.found-broken-remnant.selection.delete-remnant-and-relink-existing-executable"
            case .deleteRemnantAndReinstall:
                return "repair-package.remnant-removal.found-broken-remnant.selection.delete-remnant-and-reinstall"
            case .reinstallWithoutRemnantRemoval:
                return "repair-package.remnant-removal.found-broken-remnant.selection.reinstall-without-remnant-removal"
            }
        }

        var additionalExplanation: LocalizedStringKey?
        {
            switch self
            {
            case .deleteRemnantAndRelinkExistingExecutable:
                return "repair-package.remnant-removal.found-broken-remnant.selection.delete-remnant-and-relink-existing-executable.note"
                
            case .deleteRemnantAndReinstall:
                return nil
            case .reinstallWithoutRemnantRemoval:
                return "repair-package.remnant-removal.found-broken-remnant.selection.reinstall-without-remnant-removal.note"
            }
        }
    }

    @Environment(ReinstallCorruptedPackageView.ReinstallProgressTracker.self) var reinstallProgressTracker

    @State private var selectedResolution: RemnantResolution = .deleteRemnantAndReinstall

    let brokenRemnantURL: URL
    let unlinkedCaskExecutableURL: URL

    var body: some View
    {
        Text("repair-package.remnant-removal.found-broken-remnant.explanation")

        VStack(alignment: .leading, spacing: 3)
        {
            Text("repair-package.remnant-removal.remnant-location.label")

            PathControl(urlToShow: brokenRemnantURL, style: .standard, width: 300)
        }

        Form
        {
            Picker(selection: $selectedResolution)
            {
                ForEach(RemnantResolution.allCases)
                { resolutionOption in
                    if case .deleteRemnantAndRelinkExistingExecutable = resolutionOption {
                        EmptyView()
                    }
                    else
                    {
                        VStack(alignment: .leading)
                        {
                            Text(resolutionOption.label)

                            if let additionalExplanation = resolutionOption.additionalExplanation
                            {
                                Text(additionalExplanation)
                                    .font(.caption)
                                    .foregroundColor(Color(nsColor: NSColor.systemGray))
                            }
                        }
                    }
                }
            } label: {
                Text("repair-package.remnant-removal.found-broken-remnant.selection.picker-title")
            }
            .pickerStyle(.radioGroup)
        }
        .toolbar
        {
            ToolbarItem(placement: .primaryAction)
            {
                Button
                {
                    reinstallProgressTracker.solveRemnant(
                        resolutionType: selectedResolution,
                        unlinkedExecutableURL: unlinkedCaskExecutableURL,
                        brokenExecutableInApplicationFolderURL: brokenRemnantURL
                    )
                } label: {
                    Text("action.continue")
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}

private struct RemnantRemovalPermissionsView_WorkingApplicationFound: View
{
    @Injected(\.appConstants) var appConstants: AppConstants
    @Injected(\.appState) var appState: AppState
    
    @Environment(ReinstallCorruptedPackageView.ReinstallProgressTracker.self) var reinstallProgressTracker
    
    let workingApplication: Application
    let parentDismiss: DismissAction

    public enum RemnantResolution: Identifiable, Hashable, CaseIterable
    {
        var id: Self { self }
        
        case intentionallyLeftEmptyToForceTheUserToChoose
        
        case continueRepair
        case deleteWorkingRemnantAndContinue
        
        var label: LocalizedStringKey
        {
            switch self {
            case .intentionallyLeftEmptyToForceTheUserToChoose:
                return ""
            case .continueRepair:
                return "repair-package.remnant-removal.found-working-app.selection.continue-repair"
            case .deleteWorkingRemnantAndContinue:
                return "repair-package.remnant-removal.found-working-app.selection.delete-working-remnant"
            }
        }
        
        var additionalExplanation: LocalizedStringKey?
        {
            switch self {
            case .intentionallyLeftEmptyToForceTheUserToChoose:
                return nil
            case .continueRepair:
                return "repair-package.remnant-removal.found-working-app.selection.continue-repair.note"
            case .deleteWorkingRemnantAndContinue:
                return "repair-package.remnant-removal.found-working-app.selection.delete-working-remant.note"
            }
        }
    }
    
    @State private var selectedResolution: RemnantResolution = .intentionallyLeftEmptyToForceTheUserToChoose
    
    var body: some View
    {
        Text("repair-package.remnant-removal.found-working-application-where-remnant-was-expected.explanation")

        PathControl(urlToShow: workingApplication.url, style: .standard, width: 300)
        
        Picker(selection: $selectedResolution)
        {
            ForEach(RemnantResolution.allCases)
            { resolutionOption in
                if case .intentionallyLeftEmptyToForceTheUserToChoose = resolutionOption {
                    EmptyView()
                }
                else
                {
                    VStack(alignment: .leading)
                    {
                        Text(resolutionOption.label)

                        if let additionalExplanation = resolutionOption.additionalExplanation
                        {
                            Text(additionalExplanation)
                                .font(.caption)
                                .foregroundColor(Color(nsColor: NSColor.systemGray))
                        }
                    }
                }
            }
            
        } label: {
            Text("repair-package.remnant-removal.found-working-application-where-remnant-was-expected.suggestion")
        }
        .pickerStyle(.radioGroup)
        .toolbar
        {
            ToolbarItem(placement: .primaryAction)
            {
                Button
                {
                    switch selectedResolution
                    {
                    case .intentionallyLeftEmptyToForceTheUserToChoose:
                        break
                        
                    case .continueRepair:
                        reinstallProgressTracker.corruptedPackageReinstallationStage = .installing
                    case .deleteWorkingRemnantAndContinue:
                        do
                        {
                            try FileManager.default.removeItem(at: workingApplication.url)
                            
                            reinstallProgressTracker.corruptedPackageReinstallationStage = .installing
                            
                        } catch let workingappRemovalError {
                            appConstants.logger.error("Couldn't remove working remnant at \(workingApplication.url, privacy: .public): \(workingappRemovalError.localizedDescription, privacy: .public)")
                            
                            parentDismiss()
                            
                            appState.showAlert(errorToShow: .couldNotCompleteSpirytusPackageRepair(.couldNotDeleteBrokenExecutable(error: workingappRemovalError.localizedDescription)))
                        }
                    }
                } label: {
                    Text("action.continue")
                }
                .disabled(selectedResolution == .intentionallyLeftEmptyToForceTheUserToChoose)
            }
        }
    }
}
