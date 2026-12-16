import Foundation

/// Exactly one current local session and one pulled sentence. This is separate
/// from the user's pending translation or chat request, including first sentences.
@MainActor
final class VoiceResponder {
    private var activeID: UUID?
    private var warming: Task<Void, Never>?
    private var job: Task<Void, Never>?
    private var waiting: ResponseChannel?
    private var buffer = Data()
    private var nextPage = 0

    func prepare() {
        warming?.cancel()
        warming = Task { await NeuralVoice.shared.prepare() }
    }

    func handle(_ request: VoiceRequest, reply: ResponseChannel,
                diagnose: @escaping @MainActor (VoiceStep) -> Void,
                stillAllowed: @escaping @MainActor () -> Bool) {
        if request.page == -1 {
            if activeID == request.voiceID {
                diagnose(.voiceCancelled)
                clear()
            }
            reply.send(Data())
            return
        }
        if request.page > 0 {
            guard request.voiceID == activeID, request.page == nextPage, !buffer.isEmpty else {
                reply.send(Data())
                return
            }
            send(request, reply)
            return
        }
        clear()
        activeID = request.voiceID
        diagnose(.voiceRequest)
        waiting = reply
        job = Task { [weak self] in
            let data = try? await NeuralVoice.shared.render(request, forWatch: true)
            guard let self, !Task.isCancelled, self.activeID == request.voiceID,
                  let response = self.waiting else { return }
            self.waiting = nil
            self.job = nil
            guard let data, !data.isEmpty, stillAllowed() else {
                diagnose(.voiceFailed)
                self.clear()
                response.send(Data())
                return
            }
            diagnose(.voiceReady)
            self.buffer = data
            self.send(request, response)
        }
    }

    private func send(_ request: VoiceRequest, _ reply: ResponseChannel) {
        let start = request.page * VoiceRequest.pageBytes
        let end = min(start + VoiceRequest.pageBytes, buffer.count)
        guard start < end else { clear(); reply.send(Data()); return }
        let piece = VoiceFragment(voiceID: request.voiceID, page: request.page,
                                  last: end == buffer.count, bytes: buffer.subdata(in: start..<end))
        guard piece.matches(request), let data = try? Wire.pack(piece) else {
            clear()
            reply.send(Data())
            return
        }
        job?.cancel()
        if piece.last {
            clear()
        } else {
            nextPage += 1
            job = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(6)) } catch { return }
                if self?.activeID == request.voiceID { self?.clear() }
            }
        }
        reply.send(data)
    }

    private func clear() {
        job?.cancel()
        job = nil
        activeID = nil
        buffer = Data()
        nextPage = 0
        let pending = waiting
        waiting = nil
        pending?.send(Data())
    }

    func stop() {
        warming?.cancel()
        warming = nil
        clear()
    }
}
