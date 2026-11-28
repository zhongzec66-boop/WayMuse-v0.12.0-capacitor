import Foundation

enum StudySearch {
    struct Source: Identifiable, Codable {
        let title: String
        let url: URL
        let excerpt: String
        var id: URL { url }
    }
    static func search(_ text: String) async throws -> [Source] {
        var parts = URLComponents(string: "https://zh.wikipedia.org/w/api.php")!
        parts.queryItems = ["action":"query","format":"json","list":"search","srsearch":String(text.prefix(250)),"srlimit":"4"].map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        let (data,response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        struct Hit: Decodable { let title: String; let pageid: Int; let snippet: String }
        struct Query: Decodable { let search: [Hit] }
        struct Result: Decodable { let query: Query }
        return try JSONDecoder().decode(Result.self, from: data).query.search.compactMap { hit in
            guard let link = URL(string: "https://zh.wikipedia.org/?curid=" + String(hit.pageid)) else { return nil }
            let snippet = hit.snippet.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
            return Source(title: hit.title, url: link, excerpt: String(snippet.prefix(400)))
        }
    }
}
