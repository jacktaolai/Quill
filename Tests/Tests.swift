import Foundation

final class Mock: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        precondition(request.url?.absoluteString == "https://api.deepseek.com/chat/completions")
        precondition(request.httpMethod == "POST")
        precondition(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + Tests.fake)
        let body = #"{"corrected":"I like tea.","edits":[{"before":"喜欢","after":"like","kind":"中译英","why":"喜欢用 like。"}]}"#
        let payload = try! JSONSerialization.data(withJSONObject:["choices":[["message":["content":body]]]])
        client!.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode:200,httpVersion:nil,headerFields:nil)!, cacheStoragePolicy:.notAllowed)
        client!.urlProtocol(self, didLoad: payload)
        client!.urlProtocolDidFinishLoading(self)
    }
}

@main
struct Tests {
    static let fake = "sk-" + String(repeating:"A", count:32)
    static func main() async throws {
        precondition(!Config("DEEPSEEK_API_KEY=sk-short").ready)
        precondition(!Config("DEEPSEEK_API_KEY=" + fake + "****").ready)
        let config = Config("DEEPSEEK_API_KEY='\(fake)'\nDEEPSEEK_MODEL=new")
        precondition(config.ready && config.model == "new")
        let settings = URLSessionConfiguration.ephemeral
        settings.protocolClasses = [Mock.self]
        let response = try await DeepSeek.review("I 喜欢 tea.", mode:.fix, config:config, session:URLSession(configuration:settings))
        precondition(response.output() == "I like tea." && response.changes.first?.edit.kind == "中译英")
        let hinted = "this is a good des(听起来很好怎么说)"
        let hintReview = Local.review(hinted)
        precondition(hintReview.output() == "That sounds good.")
        precondition(hintReview.output(skipping: [0]) == hinted)
        precondition(WritingHint.meaning(in: "I want a ref（退款用英文怎么说？）") == "退款")
        precondition(WritingHint.meaning(in: "We meet tomorrow (下午三点)") == nil)
        precondition(WritingHint.meaning(in: "He asked how to say this.") == nil)
        precondition(WritingHint.offline("It was raining. " + hinted) == nil)
        print("PASS parenthetical hints, undo and ordinary asides")
        let sample = Local.review(Local.example)
        precondition(sample.output() == "I want to use English to write prompts, but I often make grammar mistakes.")
        precondition(sample.changes.count == 3)
        precondition(sample.output(skipping:[sample.changes[1].id]).contains("提示词"))
        precondition(Local.review("i want use englisg,but there are many grammery mistake and spell mistake").output() == "I want to use English, but there are many grammar and spelling mistakes")
        let symbols = ["😊", "我", "们", "?", "！", " ", "\n", "a", "é", "like", "it's", "a", "中", "🇨🇳", "👨‍👩‍👧"]
        func random() -> String { (1...Int.random(in: 1...50)).map { _ in symbols.randomElement()! }.joined() }
        for _ in 1...800 {
            let before = random(), after = random() + "end"
            let review = try Review.validated(source: before, corrected: after, edits:[])
            precondition(review.output() == after)
            precondition(review.output(skipping: Set(review.changes.map(\.id))) == before)
        }
        print("Config, local rules, mocked DeepSeek and 800 mixed-language diff tests passed")
    }
}
