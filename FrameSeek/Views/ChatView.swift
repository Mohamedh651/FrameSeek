import SwiftUI
import MapKit
import Photos

private struct ChatMessage: Identifiable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
    var answer: PhotoAnswer?
    var isThinking = false
}

private struct DetailTarget: Identifiable {
    let id: String
    let asset: PHAsset
}

/// "Ask your photos anything": where you were, when something happened, what's in them, how many.
struct ChatView: View {
    @EnvironmentObject private var appModel: AppModel
    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var busy = false
    @State private var assistant: PhotoAssistant?
    @State private var detailTarget: DetailTarget?
    @FocusState private var focused: Bool

    private let suggestions = [
        "Where was I on Dec 1st?",
        "When did I last see snow?",
        "Show me food from last month",
        "How many photos of dogs do I have?",
    ]

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if messages.isEmpty { emptyState }
                        ForEach(messages) { message in
                            bubble(message).id(message.id)
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.last?.id) { _, id in
                    withAnimation { proxy.scrollTo(id, anchor: .top) }
                }
            }
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle("Ask")
            .fullScreenCover(item: $detailTarget) { PhotoDetailView(asset: $0.asset) }
        }
        .onAppear {
            if assistant == nil {
                assistant = PhotoAssistant(textEncoder: appModel.textEncoder, embeddingStore: appModel.embeddingStore)
                ModelParser.prewarm()
            }
        }
    }

    // MARK: pieces

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "bubble.left.and.text.bubble.right")
                .font(.system(size: 40))
                .foregroundStyle(.tint)
            Text("Ask your photos anything")
                .font(.title2.bold())
            Text("Where you were, when something happened, what's in them, or how many.")
                .foregroundStyle(.secondary)
            ForEach(suggestions, id: \.self) { s in
                Button(s) { send(s) }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        }
        .padding(.top, 40)
    }

    @ViewBuilder
    private func bubble(_ message: ChatMessage) -> some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 48)
                Text(message.text)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Color.accentColor, in: .rect(cornerRadius: 18))
                    .foregroundStyle(.white)
            }
        case .assistant:
            VStack(alignment: .leading, spacing: 10) {
                if message.isThinking {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Looking through your photos…").foregroundStyle(.secondary)
                    }
                } else {
                    Text(message.text)
                }
                if let answer = message.answer {
                    if !answer.places.isEmpty { placesMap(answer.places) }
                    if !answer.photoIDs.isEmpty { photoStrip(answer.photoIDs) }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 18))
        }
    }

    private func placesMap(_ places: [PhotoPlace]) -> some View {
        Map(initialPosition: .automatic) {
            ForEach(places) { place in
                Marker(place.name ?? "Photo spot", systemImage: "photo", coordinate: place.coordinate)
            }
        }
        .frame(height: 170)
        .clipShape(.rect(cornerRadius: 12))
        .allowsHitTesting(false)
    }

    private func photoStrip(_ ids: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 6) {
                ForEach(ids, id: \.self) { id in
                    PhotoThumbnailView(localIdentifier: id)
                        .frame(width: 96, height: 96)
                        .clipShape(.rect(cornerRadius: 8))
                        .contentShape(Rectangle())
                        .onTapGesture { openDetail(id) }
                }
            }
        }
        .frame(height: 96)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask your photos anything…", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .submitLabel(.send)
                .onSubmit { send(draft) }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 20))
            Button {
                send(draft)
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 34))
            }
            .disabled(busy || draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: actions

    private func send(_ text: String) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !busy, let assistant else { return }
        draft = ""
        busy = true
        messages.append(ChatMessage(role: .user, text: question))
        let thinking = ChatMessage(role: .assistant, text: "", isThinking: true)
        messages.append(thinking)
        Task {
            let answer = await assistant.answer(question)
            if let i = messages.firstIndex(where: { $0.id == thinking.id }) {
                messages[i].text = answer.text
                messages[i].answer = answer
                messages[i].isThinking = false
            }
            busy = false
        }
    }

    private func openDetail(_ id: String) {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return }
        detailTarget = DetailTarget(id: id, asset: asset)
    }
}
