//
//  Package Reinstallation Stage.swift
//  Cork
//
//  Created by David Bureš on 04.04.2023.
//

import Foundation
import CorkTerminalFunctions

enum PackageReinstallationStage
{
    case installing, finished, failed(outputs: [TerminalOutput])
}
