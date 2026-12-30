//
//  Logs View.swift
//  Cork
//
//  Created by David Bureš - P on 29.12.2026.
//  https://www.donnywals.com/modern-logging-with-the-oslog-framework-in-swift/

import CorkShared
import OSLog
import QuickLookThumbnailing
import SwiftUI

struct LogsView: View
{
    let logs: [OSLogEntry]

    init()
    {
        let logStore = try! OSLogStore(scope: .currentProcessIdentifier)
        self.logs = try! logStore.getEntries().compactMap
        { entry in
            guard let logEntry = entry as? OSLogEntryLog,
                  logEntry.subsystem.starts(with: "eu.davidbures") == true
            else
            {
                return nil
            }

            return logEntry
        }
    }

    @State private var isShowingLogsSharePopup: Bool = false

    var body: some View
    {
        List(logs, id: \.self)
        { log in
            VStack(alignment: .leading)
            {
                Text(log.date, format: .dateTime)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(log.composedMessage)
            }
        }
        .toolbar
        {
            ToolbarItem(placement: .primaryAction)
            {
                ShareLogsButton(
                    isShowingLogsSharePopup: $isShowingLogsSharePopup,
                    logs: logs
                )
            }
        }
    }
}

private struct ShareLogsButton: View
{
    @Binding var isShowingLogsSharePopup: Bool

    let logs: [OSLogEntry]

    var body: some View
    {
        Button
        {
            isShowingLogsSharePopup.toggle()
        } label: {
            Label("action.share-logs", systemImage: "square.and.arrow.up")
        }
        .popover(isPresented: $isShowingLogsSharePopup, attachmentAnchor: .point(.topLeading), arrowEdge: .top)
        {
            ShareLogsView(logs: logs)
        }
    }
}

private struct ShareLogsView: View
{
    let logs: [OSLogEntry]

    private let timestamp: Date = .now

    var body: some View
    {
        VStack(alignment: .center)
        {
            Text("logs.drag-instructions")

            VStack(alignment: .center)
            {
                Image(nsImage: NSWorkspace.shared.icon(for: .log))
                    .resizable()
                    .frame(width: 60, height: 60, alignment: .center)

                Text("Cork Logs - \(timestamp.formatted(date: .complete, time: .shortened)).log")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .wiggling()
            .draggable(CorkLogsFile(logs: logs, timestamp: timestamp))
        }
        .padding()
    }
}
