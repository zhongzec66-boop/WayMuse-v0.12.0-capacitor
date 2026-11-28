import SwiftUI

struct JournalPage: View {
    @EnvironmentObject var store: StudentStore
    @State private var editing: MemoryItem?
    @State private var library = false
    @State private var filterDay: Date?
    private let cream = Color(red: 1, green: 0.981, blue: 0.81)
    private var entries: [MemoryItem] {
        store.memories.filter { $0.kind == "diary" }.sorted { $0.createdAt > $1.createdAt }
    }
    private var days: [Date] {
        (-6...0).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Date()) }
    }
    private func compose(on day: Date) {
        editing = MemoryItem(text: "", kind: "diary", createdAt: day)
    }
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 18) {
                HStack {
                    Button { library = true } label: { Image(systemName: "books.vertical") }.accessibilityLabel("记忆与文件")
                    Spacer()
                    Text("我的日记").font(.headline)
                    Spacer()
                    Button { filterDay = nil } label: { Image(systemName: "calendar") }.accessibilityLabel("显示全部日记")
                }
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { day in
                        let filled = entries.contains { Calendar.current.isDate($0.createdAt, inSameDayAs: day) }
                        Button {
                            if filled { filterDay = day } else { compose(on: day) }
                        } label: {
                            VStack(spacing: 8) {
                                Text(day, format: .dateTime.day()).font(.caption)
                                Group { if filled { JournalCat() } else { Image(systemName: "plus") } }
                                    .frame(width: 32,height: 32).background(.white.opacity(0.8), in: Circle())
                            }.frame(maxWidth: .infinity)
                        }.foregroundStyle(filterDay.map { Calendar.current.isDate(day, inSameDayAs: $0) } == true ? Color.green : Color.primary)
                    }
                }
            }.padding(18)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    let visible = entries.filter { entry in filterDay.map { Calendar.current.isDate($0, inSameDayAs: entry.createdAt) } ?? true }
                    if visible.isEmpty {
                        Button("写下第一篇日记") { compose(on: filterDay ?? Date()) }.frame(maxWidth: .infinity).padding(.vertical, 48)
                    }
                    ForEach(visible) { entry in
                        Button { editing = entry } label: {
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .trailing) {
                                    Text(entry.createdAt, format: .dateTime.month(.defaultDigits).day())
                                    Text(entry.createdAt, style: .time)
                                }.font(.caption2).foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 12) {
                                    Text(entry.text).font(.body).lineSpacing(5).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
                                    HStack { if entry.shareWithAgent == true { Label("WayMuse 可参考",systemImage:"quote.bubble").font(.caption2) }; Spacer(); JournalCat().frame(width: 38,height: 38) }
                                }.padding(16).background(Color(red:1,green:0.976,blue:0.935), in: RoundedRectangle(cornerRadius:16))
                            }
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 14).padding(.top, 24).padding(.bottom, 76)
            }.frame(maxWidth:.infinity).background(.white, in: RoundedRectangle(cornerRadius:24))
            .overlay(alignment:.bottomTrailing) {
                Button { compose(on: Date()) } label: { Image(systemName:"square.and.pencil").padding(16).foregroundStyle(.white).background(.black,in:Circle()) }.accessibilityLabel("写日记").padding(14)
            }
        }.background(cream).sheet(item:$editing) { JournalEditor(entry:$0, store:store) }
        .sheet(isPresented:$library) { NavigationStack { MemoriesNativeView().navigationTitle("记忆与文件").toolbar { Button("完成") { library = false } } } }
    }
}

private struct JournalEditor: View {
    @State var entry: MemoryItem
    @ObservedObject var store: StudentStore
    @Environment(\.dismiss) var dismiss
    @State private var deleting = false
    var body: some View {
        NavigationStack {
            Form {
                DatePicker("记录时间",selection:$entry.createdAt,in: ...Date())
                TextEditor(text:$entry.text).frame(minHeight:180)
                Toggle("允许 WayMuse 在聊天中参考这篇",isOn:Binding(get:{entry.shareWithAgent == true},set:{entry.shareWithAgent = $0}))
                Text("开启后，最近三篇已允许的日记摘录可随聊天发送给模型。总开关在设置的「聊天与记忆」。").font(.caption).foregroundStyle(.secondary)
                if store.memories.contains(where: { $0.id == entry.id }) { Button("删除日记", role:.destructive) { deleting = true } }
            }.navigationTitle("写日记").navigationBarTitleDisplayMode(.inline).toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) { Button("保存") {
                    if store.memories.contains(where:{ $0.id == entry.id }) { store.updateMemory(entry) } else { store.addMemory(entry) }
                    if store.error == nil { dismiss() }
                }.disabled(entry.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty) }
            }.confirmationDialog("删除这篇日记？",isPresented:$deleting) { Button("删除",role:.destructive) { store.deleteMemory(id:entry.id); if store.error == nil { dismiss() } } }
        }
    }
}

