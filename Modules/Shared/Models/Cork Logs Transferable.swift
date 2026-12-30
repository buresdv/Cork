//
//  Cork Logs Transferable.swift
//  CorkShared
//
//  Created by David Bureš - P on 30.12.2026.
//

import CoreTransferable
@preconcurrency import OSLog
import UniformTypeIdentifiers

public struct CorkLogsFile: Transferable
{    
    private let logs: [OSLogEntry]
    private let timestamt: Date

    public init(
        logs: [OSLogEntry],
        timestamp: Date
    )
    {
        self.logs = logs
        self.timestamt = timestamp
    }

    public static var transferRepresentation: some TransferRepresentation
    {
        FileRepresentation(exportedContentType: .log)
        { logsFile in
            let fileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("Cork Logs - \(logsFile.timestamt.formatted(date: .complete, time: .shortened))")
                .appendingPathExtension("log")

            let contents = logsFile.logs
                .map { String("[\($0.date.formatted(date: .abbreviated, time: .complete))] \($0.composedMessage)") }
                .joined(separator: "\n")

            try contents.write(
                to: fileURL,
                atomically: true,
                encoding: .utf8
            )

            return SentTransferredFile(fileURL)
        }
    }
}
