import SwiftUI

struct SavedSongsView: View {
    @ObservedObject var store: SavedSongsStore
    let onSelectSong: (SavedSong) -> Void

    var body: some View {
        NavigationView {
            Group {
                if store.songs.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 48))
                            .foregroundColor(Color(red: 0.96, green: 0.62, blue: 0.04).opacity(0.8))
                        Text("Chưa có bài tủ nào được lưu")
                            .font(.headline)
                            .foregroundColor(.white)
                        Text("Khi mở video trên tab YouTube Tone và chỉnh xong tone hợp giọng, bấm \"Lưu Tone\" để app tự nhớ cho lần hát sau.")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.65))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(red: 0.06, green: 0.07, blue: 0.11).ignoresSafeArea())
                } else {
                    List {
                        ForEach(store.songs) { song in
                            Button {
                                onSelectSong(song)
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(song.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.white)
                                            .lineLimit(2)
                                        Text("Tốc độ: \(String(format: "%.2fx", song.tempo))")
                                            .font(.caption)
                                            .foregroundColor(.white.opacity(0.6))
                                    }

                                    Spacer()

                                    Text("\(SavedSongsStore.formatSemitones(song.semitones))")
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(
                                            Capsule()
                                                .fill(Color(red: 0.96, green: 0.62, blue: 0.04).opacity(0.22))
                                        )
                                        .foregroundColor(Color(red: 0.96, green: 0.62, blue: 0.04))
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(Color(red: 0.11, green: 0.13, blue: 0.19))
                        }
                        .onDelete(perform: store.remove)
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color(red: 0.06, green: 0.07, blue: 0.11).ignoresSafeArea())
                }
            }
            .navigationTitle("Bài Tủ Karaoke")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}
