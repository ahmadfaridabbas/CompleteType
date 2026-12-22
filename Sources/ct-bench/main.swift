import CompleteTypeCore
import Foundation

// Usage: ct-bench model.gguf   Prints a suggestion and timing for sample texts.
let engine = Engine()
let sem = DispatchSemaphore(value: 0)
var t0 = Date()
engine.load(path: CommandLine.arguments[1]) { e in
    if let e { print(e.localizedDescription); exit(1) }
    sem.signal()
}
sem.wait()
print(String(format: "loaded in %.1fs", Date().timeIntervalSince(t0)))
func run(_ text: String, instructions: String = "", clipboard: String = "") {
    var r = CompletionRequest(text: text)
    r.instructions = instructions; r.clipboard = clipboard
    let t = Date()
    engine.complete(r) { out in
        let ms = Int(Date().timeIntervalSince(t) * 1000)
        print("\(ms)ms\t…\(text.suffix(48).replacingOccurrences(of: "\n", with: "⏎"))[\(out ?? "—")]")
        sem.signal()
    }
    sem.wait()
}
run("warm up the model with this")
run("Hi Sarah,\n\nThank you for your email. I wanted to let you know that I will be")
run("Hi Sarah,\n\nThank you for your email. I wanted to let you know that I will be ")
run("Hi Sarah,\n\nThank you for your email. I wanted to let you know that I will be able to atte")
run("Please let me know if you have any ques")
run("I look forward to hea")
run("The meeting has been moved to Thursday, so we should")
run("can you send me the")
run("What is the capital of France?")
run("The capital of France is")
run("Dear Professor, I am writing to request an ext")
run("Milk\nEggs\nBread\n")
run("مرحبا، كيف")
run("Hi, regarding the invoice, the total amount is", clipboard: "Invoice 2291. Total due: $4,310.00 by 15 January.")
run("Cheers,\n", instructions: "My name is Alex Morgan.")
let doc = String(repeating: "The project is going well and the team is making steady progress on every milestone. ", count: 60)
run(doc + "Next week we will")
run(doc + "Next week we will s")
engine.shutdown()
