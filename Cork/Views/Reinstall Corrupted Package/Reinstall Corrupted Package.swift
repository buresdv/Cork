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

        private
        func checkIfApplicationRemnantInApplicationsFolderWouldBlockRepair() -> Bool
        {
            if self.corruptedPackage.url.packageType == .cask
            {
                return false
            }
            else
            {
                return false
            }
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
                switch self {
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
                        return .remnantIsActuallyBrokenAsExpected(url: remnantDiscoveryResult)
                    }
                    else
                    {
                        return nil
                    }
                } catch let remnantDiscoveryError {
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
                    consolidatedErrors.append(.standardError(terminalOutputLine))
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
                let remnantURL: URL = switch remnantDiscoveryResult
                {
                case .remnantIsActuallyBrokenAsExpected(let remnantURL):
                    remnantURL
                case .remnantIsAWorkingAppSoWeProbablyGotTheWrongExecutable(let workingApp):
                    workingApp.url
                }
                
                VStack(alignment: .leading, spacing: 7)
                {
                    switch remnantDiscoveryResult
                    {
                    case .remnantIsActuallyBrokenAsExpected(let remnantURL):
                        RemnantRemovalPermissionsView_BrokenRemnantFound(brokenRemnantURL: remnantURL)
                    case .remnantIsAWorkingAppSoWeProbablyGotTheWrongExecutable(let workingApp):
                        RemnantRemovalPermissionsView_WorkingApplicationFound(workingApplication: workingApp)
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
            case .failed(let errorOutputs):
                errorOutputs.outputView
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
        
        case deleteRemnantAndReinstall
        case reinstallWithoutRemnantRemoval
        case deleteRemnantAndRelinkExistingExecutable
        
        var label: LocalizedStringKey
        {
            switch self
            {
            case .deleteRemnantAndReinstall:
                return "repair-package.remnant-removal.found-broken-remnant.selection.delete-remnant-and-reinstall"
            case .reinstallWithoutRemnantRemoval:
                return "repair-package.remnant-removal.found-broken-remnant.selection.reinstall-without-remnant-removal"
            case .deleteRemnantAndRelinkExistingExecutable:
                return "repair-package.remnant-removal.found-broken-remnant.selection.delete-remnant-and-relink-existing-executable"
            }
        }
        
        var additionalExplanation: LocalizedStringKey?
        {
            switch self {
            case .deleteRemnantAndReinstall:
                return nil
            case .reinstallWithoutRemnantRemoval:
                return "repair-package.remnant-removal.found-broken-remnant.selection.reinstall-without-remnant-removal.note"
            case .deleteRemnantAndRelinkExistingExecutable:
                return nil
            }
        }
    }
    
    @State private var selectedResolution: RemnantResolution = .deleteRemnantAndReinstall
    
    let brokenRemnantURL: URL
    
    var body: some View
    {
        Text("repair-package.remnant-removal.found-broken-remnant.explanation")
        
        VStack(alignment: .leading, spacing: 3)
        {
            Text("repair-package.remnant-removal.remnant-location.label")
            
            PathControl(urlToShow: brokenRemnantURL, style: .standard, width: 200)
        }
        
        Form
        {
            Picker(selection: $selectedResolution)
            {
                ForEach(RemnantResolution.allCases)
                { resolutionOption in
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
    let workingApplication: Application
    
    var body: some View
    {
        Text("repair-package.remnant-removal.found-working-application-where-remnant-was-expected.explanation")
        
        PathControl(urlToShow: workingApplication.url, style: .standard, width: 200)
    }
}
