import SwiftUI

struct BottomHUD: View {
    @Bindable var model: CameraModel

    var body: some View {
        VStack(spacing: 12) {
            if model.recentCaptures.count > 1 {
                RecentStrip(model: model)
            }
            ModePicker(model: model)
            HStack {
                LatestThumbnail(model: model)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ShutterButton(
                    mode: model.mode,
                    isRecording: model.isRecording,
                    isEnabled: model.isRunning && !model.isCapturingPhoto && !model.isStartingRecording
                ) {
                    model.shutterPressed()
                }
                Button {
                    model.openPhotos()
                } label: {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Open Photos")
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 28)
        }
        .padding(.top, 12)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.55))
    }
}

private struct ModePicker: View {
    @Bindable var model: CameraModel

    var body: some View {
        HStack(spacing: 22) {
            ForEach(CameraModel.Mode.allCases) { mode in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { model.setMode(mode) }
                } label: {
                    Text(mode.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(1.6)
                        .foregroundStyle(model.mode == mode ? Color.yellow : Color.white.opacity(0.75))
                }
                .buttonStyle(.plain)
                .disabled(model.isRecording)
            }
        }
        .opacity(model.isRecording ? 0.4 : 1)
    }
}

private struct LatestThumbnail: View {
    @Bindable var model: CameraModel

    var body: some View {
        Button {
            if let item = model.recentCaptures.first { model.open(item) }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.white.opacity(0.12))
                if let item = model.recentCaptures.first {
                    Thumbnail(item: item)
                        .id(item.id)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .frame(width: 48, height: 48)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1.5))
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: model.recentCaptures.first?.id)
        }
        .buttonStyle(.plain)
        .disabled(model.recentCaptures.isEmpty)
        .help("Show Last Capture")
    }
}

private struct RecentStrip: View {
    @Bindable var model: CameraModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(model.recentCaptures) { item in
                    Button { model.open(item) } label: {
                        Thumbnail(item: item)
                            .frame(width: 34, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 28)
        }
        .frame(height: 34)
    }
}

private struct Thumbnail: View {
    let item: CaptureItem

    var body: some View {
        Image(nsImage: item.thumbnail)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if item.kind == .video {
                    Image(systemName: "video.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(.white)
                        .padding(3)
                }
            }
    }
}
