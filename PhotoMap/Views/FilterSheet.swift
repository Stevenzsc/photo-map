import SwiftUI

struct FilterSheet: View {
    @EnvironmentObject var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PhotoFilter

    init(filter: PhotoFilter) {
        _draft = State(initialValue: filter)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("器材") {
                    Picker("相机", selection: $draft.camera) {
                        Text("全部相机").tag(String?.none)
                        ForEach(store.cameras) { g in
                            Text(verbatim: "\(g.name) (\(g.count))").tag(String?.some(g.name))
                        }
                    }
                    .pickerStyle(.navigationLink)
                    Picker("镜头", selection: $draft.lens) {
                        Text("全部镜头").tag(String?.none)
                        ForEach(store.lenses) { g in
                            Text(verbatim: "\(g.name) (\(g.count))").tag(String?.some(g.name))
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
                Section("其他") {
                    Toggle("只看收藏", isOn: $draft.favoritesOnly)
                }
                Section("拍摄时间") {
                    Toggle("设置开始日期", isOn: Binding(
                        get: { draft.startDate != nil },
                        set: { draft.startDate = $0 ? (draft.startDate ?? Calendar.current.date(byAdding: .year, value: -1, to: Date())) : nil }))
                    if draft.startDate != nil {
                        DatePicker("从", selection: Binding(get: { draft.startDate ?? Date() }, set: { draft.startDate = $0 }), displayedComponents: .date)
                    }
                    Toggle("设置结束日期", isOn: Binding(
                        get: { draft.endDate != nil },
                        set: { draft.endDate = $0 ? (draft.endDate ?? Date()) : nil }))
                    if draft.endDate != nil {
                        DatePicker("到", selection: Binding(get: { draft.endDate ?? Date() }, set: { draft.endDate = $0 }), displayedComponents: .date)
                    }
                }
                if draft.isActive {
                    Section {
                        Button("清除全部筛选", role: .destructive) { draft = PhotoFilter() }
                    }
                }
            }
            .navigationTitle("筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用") {
                        store.filter = draft
                        dismiss()
                    }
                }
            }
        }
    }
}
