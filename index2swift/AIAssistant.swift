//
//  AIAssistant.swift
//  Hub
//
//  Created for Hub Enhancements - Task 16
//  AI Assistant with knowledge base integration for intelligent code suggestions
//

import Foundation
import Combine

// MARK: - Suggestion Source

/// Indicates the origin of a suggestion
enum SuggestionSource: Codable, Equatable {
    /// Suggestion derived from knowledge base entry
    case knowledgeBase(entryId: String)
    
    /// Suggestion from built-in AI knowledge
    case builtIn
    
    /// Hybrid suggestion combining knowledge base and built-in sources
    case hybrid(knowledgeEntryIds: [String])
    
    var description: String {
        switch self {
        case .knowledgeBase(let id):
            return "Knowledge Base (\(id.prefix(8))...)"
        case .builtIn:
            return "Built-in Knowledge"
        case .hybrid(let ids):
            return "Hybrid (\(ids.count) sources)"
        }
    }
}

// MARK: - Suggestion

/// Represents an AI-generated code suggestion with metadata
struct Suggestion: Codable, Identifiable, Equatable {
    /// Unique identifier for the suggestion
    let id: String
    
    /// The suggested code snippet
    let code: String
    
    /// Human-readable explanation of the suggestion
    let explanation: String
    
    /// Source of the suggestion
    let source: SuggestionSource
    
    /// Confidence score (0.0 to 1.0)
    let confidence: Double
    
    /// Optional programming language hint
    let language: String?
    
    /// Timestamp when suggestion was generated
    let timestamp: Date
    
    init(
        id: String = UUID().uuidString,
        code: String,
        explanation: String,
        source: SuggestionSource,
        confidence: Double,
        language: String? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.code = code
        self.explanation = explanation
        self.source = source
        self.confidence = min(max(confidence, 0.0), 1.0) // Clamp to 0.0-1.0
        self.language = language
        self.timestamp = timestamp
    }
}

// MARK: - Code Context

/// Context information for generating suggestions
struct CodeContext: Codable {
    /// Current code being edited
    let currentCode: String?
    
    /// Programming language
    let language: String?
    
    /// User's query or intent
    let query: String
    
    /// Project domain or category
    let domain: String?
    
    /// Additional context tags
    let tags: [String]
    
    init(
        currentCode: String? = nil,
        language: String? = nil,
        query: String,
        domain: String? = nil,
        tags: [String] = []
    ) {
        self.currentCode = currentCode
        self.language = language
        self.query = query
        self.domain = domain
        self.tags = tags
    }
}

// MARK: - Relevance Score

/// Scoring metrics for ranking knowledge entries
struct RelevanceScore: Comparable {
    /// Text similarity score (0.0 to 1.0)
    let textSimilarity: Double
    
    /// Recency score (0.0 to 1.0, higher for newer entries)
    let recency: Double
    
    /// Domain match score (0.0 to 1.0)
    let domainMatch: Double
    
    /// Entity match score (0.0 to 1.0)
    let entityMatch: Double
    
    /// Combined weighted score
    var combined: Double {
        // Weighted combination: text similarity is most important
        return (textSimilarity * 0.5) + (recency * 0.2) + (domainMatch * 0.2) + (entityMatch * 0.1)
    }
    
    static func < (lhs: RelevanceScore, rhs: RelevanceScore) -> Bool {
        return lhs.combined < rhs.combined
    }
}

// MARK: - AI Assistant

/// AI Assistant service integrating knowledge base for intelligent suggestions
actor AIAssistant {
    
    // MARK: - Properties
    
    /// Knowledge storage service for querying entries
    private let knowledgeService: KnowledgeStorageService
    
    /// Maximum time allowed for knowledge queries (milliseconds)
    private let queryTimeoutMs: Int
    
    /// Maximum number of knowledge entries to consider
    private let maxKnowledgeEntries: Int
    
    /// Minimum confidence threshold for suggestions
    private let minConfidence: Double
    
    // MARK: - Initialization
    
    init(
        knowledgeService: KnowledgeStorageService,
        queryTimeoutMs: Int = 200,
        maxKnowledgeEntries: Int = 10,
        minConfidence: Double = 0.3
    ) {
        self.knowledgeService = knowledgeService
        self.queryTimeoutMs = queryTimeoutMs
        self.maxKnowledgeEntries = maxKnowledgeEntries
        self.minConfidence = minConfidence
    }
    
    // MARK: - Public Methods
    
    /// Generate suggestions for the given code context
    /// - Parameter context: The code context containing query and metadata
    /// - Returns: Array of suggestions sorted by confidence
    func generateSuggestion(for context: CodeContext) async -> [Suggestion] {
        let startTime = Date()
        
        // Query knowledge base with timeout
        let knowledgeEntries = await queryKnowledge(query: context.query, domain: context.domain)
        
        let queryDuration = Date().timeIntervalSince(startTime) * 1000 // Convert to ms
        print("📊 Knowledge query completed in \(Int(queryDuration))ms")
        
        var suggestions: [Suggestion] = []
        
        // Generate suggestions from knowledge base
        if !knowledgeEntries.isEmpty {
            let knowledgeSuggestions = await generateKnowledgeBasedSuggestions(
                from: knowledgeEntries,
                context: context
            )
            suggestions.append(contentsOf: knowledgeSuggestions)
        }
        
        // Generate built-in suggestions
        let builtInSuggestions = generateBuiltInSuggestions(for: context)
        suggestions.append(contentsOf: builtInSuggestions)
        
        // Generate hybrid suggestions if we have both sources
        if !knowledgeEntries.isEmpty && !builtInSuggestions.isEmpty {
            let hybridSuggestions = generateHybridSuggestions(
                knowledgeEntries: knowledgeEntries,
                context: context
            )
            suggestions.append(contentsOf: hybridSuggestions)
        }
        
        // Filter by minimum confidence and sort
        let filteredSuggestions = suggestions
            .filter { $0.confidence >= minConfidence }
            .sorted { $0.confidence > $1.confidence }
        
        let totalDuration = Date().timeIntervalSince(startTime) * 1000
        print("✅ Generated \(filteredSuggestions.count) suggestions in \(Int(totalDuration))ms")
        
        return filteredSuggestions
    }
    
    /// Query knowledge base for relevant entries
    /// - Parameters:
    ///   - query: Search query string
    ///   - domain: Optional domain filter
    /// - Returns: Array of relevant knowledge entries
    func queryKnowledge(query: String, domain: String? = nil) async -> [OfflineKnowledgeEntry] {
        let startTime = Date()
        
        // Create a task with timeout
        let queryTask = Task {
            // Perform search
            let searchResults = await knowledgeService.search(query: query)
            
            // Filter by domain if specified
            var entries = searchResults.map { $0.entry }
            if let domain = domain {
                entries = entries.filter { $0.domainId == domain }
            }
            
            // Limit to max entries
            return Array(entries.prefix(maxKnowledgeEntries))
        }
        
        // Wait for result with timeout
        do {
            let timeoutNs = UInt64(queryTimeoutMs) * 1_000_000 // Convert ms to nanoseconds
            return try await withTimeout(nanoseconds: timeoutNs) {
                await queryTask.value
            }
        } catch {
            print("⚠️ Knowledge query timed out after \(queryTimeoutMs)ms")
            queryTask.cancel()
            return []
        }
    }
    
    /// Rank knowledge entries by relevance to the context
    /// - Parameters:
    ///   - entries: Array of knowledge entries to rank
    ///   - context: Code context for relevance calculation
    /// - Returns: Array of entries sorted by relevance score
    func rankResults(_ entries: [OfflineKnowledgeEntry], by context: CodeContext) async -> [(entry: OfflineKnowledgeEntry, score: RelevanceScore)] {
        var scoredEntries: [(entry: OfflineKnowledgeEntry, score: RelevanceScore)] = []
        
        for entry in entries {
            let score = calculateRelevanceScore(entry: entry, context: context)
            scoredEntries.append((entry, score))
        }
        
        return scoredEntries.sorted { $0.score > $1.score }
    }
    
    // MARK: - Private Methods
    
    /// Generate suggestions from knowledge base entries
    private func generateKnowledgeBasedSuggestions(
        from entries: [OfflineKnowledgeEntry],
        context: CodeContext
    ) async -> [Suggestion] {
        var suggestions: [Suggestion] = []
        
        for entry in entries {
            // Extract code examples from the entry
            let codeExamples = extractCodeExamples(from: entry)
            
            for (index, codeExample) in codeExamples.enumerated() {
                // Calculate confidence based on relevance
                let relevanceScore = calculateRelevanceScore(entry: entry, context: context)
                let confidence = relevanceScore.combined
                
                // Create explanation
                let explanation = generateExplanation(
                    for: codeExample,
                    from: entry,
                    context: context
                )
                
                let suggestion = Suggestion(
                    code: codeExample,
                    explanation: explanation,
                    source: .knowledgeBase(entryId: entry.id),
                    confidence: confidence,
                    language: context.language
                )
                
                suggestions.append(suggestion)
                
                // Limit suggestions per entry
                if index >= 2 { break }
            }
        }
        
        return suggestions
    }
    
    /// Generate built-in suggestions (placeholder for actual AI implementation)
    private func generateBuiltInSuggestions(for context: CodeContext) -> [Suggestion] {
        // This is a simplified implementation
        // In a real system, this would call an AI model or use built-in patterns
        
        var suggestions: [Suggestion] = []
        
        // Example: Generate basic Swift patterns based on query
        if let language = context.language, language.lowercased() == "swift" {
            if context.query.lowercased().contains("function") || context.query.lowercased().contains("method") {
                suggestions.append(Suggestion(
                    code: "func exampleFunction() {\n    // Implementation\n}",
                    explanation: "Basic function template",
                    source: .builtIn,
                    confidence: 0.6,
                    language: "swift"
                ))
            }
            
            if context.query.lowercased().contains("class") {
                suggestions.append(Suggestion(
                    code: "class ExampleClass {\n    // Properties and methods\n}",
                    explanation: "Basic class template",
                    source: .builtIn,
                    confidence: 0.6,
                    language: "swift"
                ))
            }
            
            if context.query.lowercased().contains("async") {
                suggestions.append(Suggestion(
                    code: "func asyncFunction() async throws -> Result {\n    // Async implementation\n}",
                    explanation: "Async function template",
                    source: .builtIn,
                    confidence: 0.7,
                    language: "swift"
                ))
            }
        }
        
        return suggestions
    }
    
    /// Generate hybrid suggestions combining knowledge and built-in sources
    private func generateHybridSuggestions(
        knowledgeEntries: [OfflineKnowledgeEntry],
        context: CodeContext
    ) -> [Suggestion] {
        var suggestions: [Suggestion] = []
        
        // Combine patterns from multiple knowledge entries
        let codeExamples = knowledgeEntries.flatMap { extractCodeExamples(from: $0) }
        
        if codeExamples.count >= 2 {
            // Create a hybrid suggestion by combining patterns
            let combinedCode = codeExamples.prefix(2).joined(separator: "\n\n// ---\n\n")
            let entryIds = knowledgeEntries.prefix(2).map { $0.id }
            
            suggestions.append(Suggestion(
                code: combinedCode,
                explanation: "Combined patterns from multiple knowledge sources",
                source: .hybrid(knowledgeEntryIds: entryIds),
                confidence: 0.75,
                language: context.language
            ))
        }
        
        return suggestions
    }
    
    /// Extract code examples from a knowledge entry
    private func extractCodeExamples(from entry: OfflineKnowledgeEntry) -> [String] {
        var codeExamples: [String] = []
        
        // Extract from entities if available
        if let entities = entry.mappedData.extractedEntities {
            let codeEntities = entities.filter { $0.type == "code_snippet" || $0.type == "function" || $0.type == "class" }
            codeExamples.append(contentsOf: codeEntities.map { $0.value })
        }
        
        // Extract from content using simple heuristics
        if let content = entry.mappedData.content {
            let extractedCode = extractCodeFromText(content)
            codeExamples.append(contentsOf: extractedCode)
        }
        
        // Extract from parsed JSON if available
        if let parsedJson = entry.mappedData.parsedJson {
            if let codeFromJson = extractCodeFromJSON(parsedJson) {
                codeExamples.append(contentsOf: codeFromJson)
            }
        }
        
        return codeExamples
    }
    
    /// Extract code blocks from text content
    private func extractCodeFromText(_ text: String) -> [String] {
        var codeBlocks: [String] = []
        
        // Look for code blocks marked with triple backticks
        let pattern = "```[a-z]*\\n([\\s\\S]*?)```"
        if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
            let nsString = text as NSString
            let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: nsString.length))
            
            for match in matches {
                if match.numberOfRanges > 1 {
                    let codeRange = match.range(at: 1)
                    let code = nsString.substring(with: codeRange)
                    codeBlocks.append(code)
                }
            }
        }
        
        return codeBlocks
    }
    
    /// Extract code from JSON structure
    private func extractCodeFromJSON(_ json: JSONValue) -> [String]? {
        // Look for common code-related keys
        if case .object(let dict) = json {
            var codes: [String] = []
            
            for (key, value) in dict {
                if key.lowercased().contains("code") || key.lowercased().contains("snippet") || key.lowercased().contains("example") {
                    if let codeString = value.getString() {
                        codes.append(codeString)
                    }
                }
            }
            
            return codes.isEmpty ? nil : codes
        }
        
        return nil
    }
    
    /// Calculate relevance score for an entry
    private func calculateRelevanceScore(entry: OfflineKnowledgeEntry, context: CodeContext) -> RelevanceScore {
        // Text similarity (simple word overlap)
        let textSimilarity = calculateTextSimilarity(
            query: context.query,
            content: entry.mappedData.content ?? entry.originalSubmission
        )
        
        // Recency score (newer entries score higher)
        let recency = calculateRecencyScore(timestamp: entry.timestamp)
        
        // Domain match
        let domainMatch: Double
        if let contextDomain = context.domain {
            domainMatch = entry.domainId == contextDomain ? 1.0 : 0.0
        } else {
            domainMatch = 0.5 // Neutral if no domain specified
        }
        
        // Entity match (check if entry has relevant entities)
        let entityMatch = calculateEntityMatch(entry: entry, context: context)
        
        return RelevanceScore(
            textSimilarity: textSimilarity,
            recency: recency,
            domainMatch: domainMatch,
            entityMatch: entityMatch
        )
    }
    
    /// Calculate text similarity using simple word overlap
    private func calculateTextSimilarity(query: String, content: String) -> Double {
        let queryWords = Set(query.lowercased().components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty })
        let contentWords = Set(content.lowercased().components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty })
        
        guard !queryWords.isEmpty else { return 0.0 }
        
        let intersection = queryWords.intersection(contentWords)
        return Double(intersection.count) / Double(queryWords.count)
    }
    
    /// Calculate recency score (exponential decay)
    private func calculateRecencyScore(timestamp: Date) -> Double {
        let daysSinceCreation = Date().timeIntervalSince(timestamp) / (24 * 60 * 60)
        
        // Exponential decay: score = e^(-days/30)
        // Entries from today: ~1.0, 30 days ago: ~0.37, 90 days ago: ~0.05
        return exp(-daysSinceCreation / 30.0)
    }
    
    /// Calculate entity match score
    private func calculateEntityMatch(entry: OfflineKnowledgeEntry, context: CodeContext) -> Double {
        guard let entities = entry.mappedData.extractedEntities, !entities.isEmpty else {
            return 0.0
        }
        
        // Check if any entity types match query keywords
        let queryLower = context.query.lowercased()
        let matchingEntities = entities.filter { entity in
            queryLower.contains(entity.type.lowercased()) || queryLower.contains(entity.value.lowercased())
        }
        
        return Double(matchingEntities.count) / Double(entities.count)
    }
    
    /// Generate explanation for a code suggestion
    private func generateExplanation(for code: String, from entry: OfflineKnowledgeEntry, context: CodeContext) -> String {
        // Extract first line or meaningful description
        let lines = code.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let firstLine = lines.first ?? "Code example"
        
        // Build explanation
        var explanation = "From knowledge base: "
        
        if let content = entry.mappedData.content, content.count < 100 {
            explanation += content
        } else {
            explanation += "Code pattern matching '\(context.query)'"
        }
        
        return explanation
    }
    
    /// Helper to execute async operation with timeout
    private func withTimeout<T>(nanoseconds: UInt64, operation: @escaping () async throws -> T) async throws -> T {
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            
            group.addTask {
                try await Task.sleep(nanoseconds: nanoseconds)
                throw AITimeoutError()
            }
            
            let result = try await group.next()!
            group.cancelAll()
            return result
        }
    }
}

// MARK: - Timeout Error

private struct AITimeoutError: Error {}
