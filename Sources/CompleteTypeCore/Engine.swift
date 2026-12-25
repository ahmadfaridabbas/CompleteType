import Accelerate
import Foundation
import llama

public struct CompletionRequest: Sendable {
    public var text: String
    public var instructions = ""
    public var clipboard = ""
    /// Phrases the user often writes, from learning.
    public var examples: [String] = []
    public var maxWords = 8
    /// 0 shows nearly everything, 1 shows only very likely text.
    public var strictness = 0.4
    public init(text: String) { self.text = text }
}

public enum EngineError: LocalizedError {
    case load(String), context, decode
    public var errorDescription: String? {
        switch self {
        case .load(let p): return "The model could not be loaded: \(p)"
        case .context: return "The model could not be started. There may not be enough free memory."
        case .decode: return "The model failed while reading text."
        }
    }
}

/// Runs a GGUF model through llama.cpp. All model work happens on one queue.
public final class Engine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "CompleteType.engine", qos: .userInitiated)
    private var model: OpaquePointer?
    private var ctx: OpaquePointer?
    private var vocab: OpaquePointer?
    private var pieces: [[UInt8]] = []
    private var stops: [Bool] = []
    private var cached: [llama_token] = []
    private var probs: [Float] = []
    private let nCtx: UInt32 = 2048
    private let nBatch = 512

    private let lock = NSLock()
    private var latest = 0

    public init() {
        llama_backend_init()
        llama_log_set({ level, text, _ in
            if level == GGML_LOG_LEVEL_ERROR, let text { fputs(String(cString: text), stderr) }
        }, nil)
    }

    deinit { unload() }

    private func unload() {
        if let ctx { llama_free(ctx) }
        if let model { llama_model_free(model) }
        ctx = nil; model = nil; vocab = nil; cached = []; pieces = []; stops = []
    }

    // MARK: Public API

    public func load(path: String, done: @escaping @Sendable (Error?) -> Void) {
        cancel()
        queue.async { [self] in
            do { try loadNow(path); done(nil) } catch { unload(); done(error) }
        }
    }

    /// Frees the model. Call before the process exits, or Metal aborts during cleanup.
    public func shutdown() {
        cancel()
        queue.sync { unload() }
    }

    /// Stops any running completion.
    public func cancel() { _ = nextTicket() }

    /// Completes text. A newer request or `cancel()` stops this one, which then returns nil.
    public func complete(_ r: CompletionRequest, done: @escaping @Sendable (String?) -> Void) {
        let ticket = nextTicket()
        queue.async { [self] in
            guard ctx != nil, isCurrent(ticket) else { return done(nil) }
            let out = try? completeNow(r, ticket: ticket)
            done(isCurrent(ticket) ? out : nil)
        }
    }

    private func nextTicket() -> Int { lock.withLock { latest += 1; return latest } }
    private func isCurrent(_ t: Int) -> Bool { lock.withLock { latest == t } }

    // MARK: Model work

    private func loadNow(_ path: String) throws {
        unload()
        var mp = llama_model_default_params()
        mp.n_gpu_layers = 999
        guard let m = llama_model_load_from_file(path, mp) else { throw EngineError.load(path) }
        model = m
        var cp = llama_context_default_params()
        cp.n_ctx = nCtx
        cp.n_batch = UInt32(nBatch)
        cp.n_threads = 4
        cp.n_threads_batch = 4
        cp.swa_full = true  // needed to rewind the cache when text changes
        cp.no_perf = true
        guard let c = llama_init_from_model(m, cp) else { throw EngineError.context }
        ctx = c
        let v = llama_model_get_vocab(m)!
        vocab = v
        let n = Int(llama_vocab_n_tokens(v))
        pieces = []; pieces.reserveCapacity(n)
        stops = []; stops.reserveCapacity(n)
        var buf = [CChar](repeating: 0, count: 512)
        for t in 0..<llama_token(n) {
            let len = Int(llama_token_to_piece(v, t, &buf, 512, 0, false))
            pieces.append(len > 0 ? buf[0..<len].map { UInt8(bitPattern: $0) } : [])
            stops.append(llama_vocab_is_eog(v, t) || llama_vocab_is_control(v, t))
        }
        probs = [Float](repeating: 0, count: n)
    }

    private func tokenize(_ s: String, start: Bool) -> [llama_token] {
        guard let vocab, start || !s.isEmpty else { return [] }
        let len = Int32(s.utf8.count)
        var out = [llama_token](repeating: 0, count: Int(len) + 8)
        // Special tokens are never parsed: the text belongs to the user.
        let n = llama_tokenize(vocab, s, len, &out, Int32(out.count), start, false)
        return n > 0 ? Array(out[0..<Int(n)]) : []
    }

    static func preamble(_ r: CompletionRequest) -> String {
        var p = ""
        if !r.instructions.isEmpty { p += "About the writer and their style: \(r.instructions.prefix(600))\n\n" }
        if !r.clipboard.isEmpty { p += "Related text:\n\(r.clipboard.prefix(800))\n\n" }
        if !r.examples.isEmpty { p += "Phrases the writer often uses:\n\(r.examples.joined(separator: "\n").prefix(600))\n\n" }
        return p.isEmpty ? "" : p + "What the writer is typing:\n"
    }

    private func decode(_ tokens: ArraySlice<llama_token>) throws {
        var i = tokens.startIndex
        while i < tokens.endIndex {
            let end = min(i + nBatch, tokens.endIndex)
            var part = Array(tokens[i..<end])
            guard llama_decode(ctx, llama_batch_get_one(&part, Int32(part.count))) == 0 else {
                llama_memory_clear(llama_get_memory(ctx), true)
                cached = []
                throw EngineError.decode
            }
            cached += part
            i = end
        }
    }

    /// Reuses whatever the model has already read and feeds it only the rest.
    private func evaluate(_ tokens: [llama_token]) throws {
        var same = 0
        while same < min(cached.count, tokens.count - 1), cached[same] == tokens[same] { same += 1 }
        if same < cached.count {
            let mem = llama_get_memory(ctx)
            if llama_memory_seq_rm(mem, 0, Int32(same), -1) {
                cached.removeLast(cached.count - same)
            } else {
                llama_memory_clear(mem, true)
                cached = []; same = 0
            }
        }
        try decode(tokens[same...])
    }

    private func softmax() {
        let logits = llama_get_logits_ith(ctx, -1)!
        let n = vDSP_Length(probs.count)
        var top: Float = 0, sum: Float = 0, count = Int32(probs.count)
        vDSP_maxv(logits, 1, &top, n)
        var neg = -top
        vDSP_vsadd(logits, 1, &neg, &probs, 1, n)
        probs.withUnsafeMutableBufferPointer { vvexpf($0.baseAddress!, $0.baseAddress!, &count) }
        vDSP_sve(probs, 1, &sum, n)
        probs.withUnsafeMutableBufferPointer { vDSP_vsdiv($0.baseAddress!, 1, &sum, $0.baseAddress!, 1, n) }
    }

    /// The likeliest token that agrees with text the user has already typed.
    private func bestMatching(_ need: ArraySlice<UInt8>) -> Int? {
        var best = -1
        var bestP: Float = 0
        for (t, piece) in pieces.enumerated() where probs[t] > bestP && !piece.isEmpty && !stops[t] {
            if zip(piece, need).allSatisfy({ $0 == $1 }) { best = t; bestP = probs[t] }
        }
        return best >= 0 ? best : nil
    }

    private func completeNow(_ r: CompletionRequest, ticket: Int) throws -> String? {
        let (context, required) = TextLogic.splitForHealing(TextLogic.window(r.text))
        var tokens = tokenize(Self.preamble(r) + context, start: true)
        let room = Int(nCtx) - 96
        if tokens.count > room { tokens = Array(tokens.suffix(room)) }
        guard !tokens.isEmpty else { return nil }
        try evaluate(tokens)

        var need = ArraySlice(Array(required.utf8))
        var out: [UInt8] = []
        var confidence = 1.0
        var complete = false
        let floor = 0.02 + 0.28 * r.strictness

        for _ in 0..<(r.maxWords * 3 + 12) {
            guard isCurrent(ticket) else { return nil }
            softmax()
            var token: Int
            if !need.isEmpty {
                guard let t = bestMatching(need) else { return nil }
                token = t
            } else {
                var p: Float = 0
                var idx: vDSP_Length = 0
                vDSP_maxvi(probs, 1, &p, &idx, vDSP_Length(probs.count))
                token = Int(idx)
                if stops[token] { complete = true; break }
                // A running average: one unsure word is fine, a vague stretch is not.
                confidence = 0.6 * confidence + 0.4 * Double(p)
                if confidence < floor || (out.isEmpty && Double(p) < floor * 0.6) { break }
            }
            var piece = pieces[token][...]
            if !need.isEmpty {
                let k = min(piece.count, need.count)
                piece = piece.dropFirst(k)
                need = need.dropFirst(k)
            }
            if let nl = piece.firstIndex(where: { $0 == 10 || $0 == 13 }) {
                out += piece[..<nl]
                complete = true
                break
            }
            // Chat-tuned models like to write "[Name]" blanks. Stop before one.
            if let b = piece.firstIndex(of: UInt8(ascii: "[")), !r.text.contains("[") {
                out += piece[..<b]
                complete = true
                break
            }
            out += piece
            var s = String(decoding: out, as: UTF8.self)
            let guarded = TextLogic.stopBeforeRepeatedPattern(s)
            if guarded != s {
                s = guarded
                out = Array(s.utf8)
                complete = true
                break
            }
            if s.split(separator: " ").count > r.maxWords { break }
            if let l = s.last, ".!?".contains(l), s.count > 12 { complete = true; break }
            try decode([llama_token(token)])
        }
        guard need.isEmpty, let s = String(validatingUTF8: out.map { CChar(bitPattern: $0) } + [0]) else { return nil }
        let trimmed = TextLogic.trim(s, maxWords: r.maxWords, complete: complete)
        return trimmed.isEmpty ? nil : trimmed
    }
}
