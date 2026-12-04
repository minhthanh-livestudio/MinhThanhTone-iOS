import Foundation
import Combine

struct SavedSong: Codable, Identifiable, Equatable {
    let id: String // YouTube videoId
    var title: String
    var url: String
    var semitones: Double
    var tempo: Double
    var updatedAt: Date
}

final class SavedSongsStore: ObservableObject {
    @Published private(set) var songs: [SavedSong] = []

    private let storageKey = "mt_saved_karaoke_songs_v1"

    init() {
        load()
    }

    func song(forVideoId videoId: String) -> SavedSong? {
        guard !videoId.isEmpty else { return nil }
        return songs.first(where: { $0.id == videoId })
    }

    func saveOrUpdate(videoId: String, title: String, url: String, semitones: Double, tempo: Double) {
        let cleanId = videoId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? "Video YouTube (\(cleanId))" : cleanTitle
        let snappedTone = Self.snapSemitones(semitones)
        let clampedTempo = Self.clampTempo(tempo)

        if let index = songs.firstIndex(where: { $0.id == cleanId }) {
            songs[index].title = finalTitle
            songs[index].url = url
            songs[index].semitones = snappedTone
            songs[index].tempo = clampedTempo
            songs[index].updatedAt = Date()
        } else {
            let item = SavedSong(
                id: cleanId,
                title: finalTitle,
                url: url,
                semitones: snappedTone,
                tempo: clampedTempo,
                updatedAt: Date()
            )
            songs.insert(item, at: 0)
        }

        songs.sort { $0.updatedAt > $1.updatedAt }
        persist()
    }

    func remove(at offsets: IndexSet) {
        songs.remove(atOffsets: offsets)
        persist()
    }

    func remove(id: String) {
        songs.removeAll { $0.id == id }
        persist()
    }

    static func snapSemitones(_ value: Double) -> Double {
        let clamped = min(max(value, -12.0), 12.0)
        let snapped = (clamped * 2.0).rounded() / 2.0
        return abs(snapped) < 0.001 ? 0.0 : snapped
    }

    static func clampTempo(_ value: Double) -> Double {
        let clamped = min(max(value, 0.50), 1.50)
        return (clamped * 20.0).rounded() / 20.0
    }

    static func formatSemitones(_ value: Double) -> String {
        let snapped = snapSemitones(value)
        if abs(snapped) < 0.001 {
            return "0 (Gốc)"
        }
        let sign = snapped > 0 ? "+" : "-"
        let mag = abs(snapped)
        if mag.rounded() == mag {
            return "\(sign)\(Int(mag))"
        }
        return String(format: "%@%.1f", sign, mag)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else {
            songs = []
            return
        }
        do {
            songs = try JSONDecoder().decode([SavedSong].self, from: data)
        } catch {
            songs = []
        }
    }

    private func persist() {
        do {
            let data = try JSONEncoder().encode(songs)
            UserDefaults.standard.set(data, forKey: storageKey)
        } catch {
            print("[SavedSongsStore] Failed to encode saved songs: \(error.localizedDescription)")
        }
    }
}
