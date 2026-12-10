import AppKit

final class ChatHistoryList: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private let transparent: Bool
    private let entries: [ChatSummary]
    private let activeID: UUID
    private let onSelect: (UUID) -> Void
    let table = NSTableView()
    let scroll = NSScrollView()
    init(entries: [ChatSummary], activeID: UUID, maximumHeight: CGFloat, width: CGFloat, transparent: Bool = false, onSelect: @escaping (UUID) -> Void) {
        self.transparent = transparent
        self.entries = entries
        self.activeID = activeID
        self.onSelect = onSelect
        super.init(nibName: nil, bundle: nil)
        preferredContentSize = NSSize(width: width, height: min(maximumHeight, CGFloat(max(1, entries.count)) * 48 + 34))
    }
    required init?(coder: NSCoder) { fatalError("Not supported") }
    override func loadView() {
        view = NSView(frame: NSRect(origin: .zero, size: preferredContentSize))
        view.appearance = NSAppearance(named: .darkAqua)
        let title = NSTextField(labelWithString: "Chats")
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("chat"))
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 48
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        if transparent { table.selectionHighlightStyle = .none }
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.focusRingType = .none
        table.dataSource = self; table.delegate = self
        table.target = self; table.action = #selector(openSelected)
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        for child in [title, scroll] { child.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(child) }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
            title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            scroll.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4)
        ])
        table.reloadData()
        if let row = entries.firstIndex(where: { $0.id == activeID }) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            table.scrollRowToVisible(row)
        }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let entry = entries[row]
        let cell = NSTableCellView()
        if transparent {
            cell.wantsLayer = true
            cell.layer?.backgroundColor = NSColor(calibratedRed: 0.38, green: 0.85, blue: 0.80, alpha: entry.id == activeID ? 0.18 : 0.06).cgColor
            cell.layer?.cornerRadius = 5
        }
        let title = NSTextField(labelWithString: entry.title)
        title.font = .systemFont(ofSize: 12, weight: entry.id == activeID ? .semibold : .regular)
        title.lineBreakMode = .byTruncatingTail
        let formatter = DateFormatter()
        formatter.dateStyle = .short; formatter.timeStyle = .short
        let detail = NSTextField(labelWithString: formatter.string(from: entry.updatedAt))
        detail.font = .systemFont(ofSize: 10)
        detail.textColor = .secondaryLabelColor
        for label in [title, detail] { label.translatesAutoresizingMaskIntoConstraints = false; cell.addSubview(label) }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: cell.topAnchor, constant: 7),
            title.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
            title.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -10),
            detail.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 3),
            detail.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            detail.trailingAnchor.constraint(equalTo: title.trailingAnchor)
        ])
        cell.toolTip = entry.title
        return cell
    }
    @objc private func openSelected() {
        let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
        guard entries.indices.contains(row) else { return }
        onSelect(entries[row].id)
    }
}
