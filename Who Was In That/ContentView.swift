//
//  ContentView.swift
//  Who Was In That
//
//  Created by Zack Powell on 11/18/25.
//

import SwiftUI
import NaturalLanguage
import Combine

// MARK: - Configuration
fileprivate let TMDB_API_KEY = "721bd7768f9f038672141c087adbcacb"
fileprivate let TMDB_IMAGE_BASE = "https://image.tmdb.org/t/p/w342" // poster size

// MARK: - TMDB MODELS

struct TMDBMovieSearchResult: Identifiable, Decodable {
    let id: Int
    let title: String?
    let overview: String?
    let release_date: String?
    let poster_path: String?
}

struct TMDBSearchResponse: Decodable {
    let results: [TMDBMovieSearchResult]
}

struct TMDBMovieCredits: Decodable {
    struct Cast: Decodable {
        let name: String
        let character: String?
    }
    let cast: [Cast]
}

struct TMDBMovieDetail: Decodable {
    let id: Int
    let title: String
    let overview: String
    let release_date: String
    let poster_path: String?
}

// MARK: - TMDB Repository

class TMDBRepository {
    private let apiKey = "721bd7768f9f038672141c087adbcacb"    // <<-- ADD YOUR KEY
    
    func searchMovies(query: String) async throws -> [TMDBMovieSearchResult] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let url = URL(string:
            "https://api.themoviedb.org/3/search/movie?api_key=\(apiKey)&query=\(encoded)"
        )!
        
        let (data, _) = try await URLSession.shared.data(from: url)
        let decoded = try JSONDecoder().decode(TMDBSearchResponse.self, from: data)
        return decoded.results
    }
    
    func getMovieDetails(id: Int) async throws -> TMDBMovieDetail {
        let url = URL(string:
            "https://api.themoviedb.org/3/movie/\(id)?api_key=\(apiKey)&language=en-US"
        )!
        
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(TMDBMovieDetail.self, from: data)
    }
    
    func getMovieCredits(id: Int) async throws -> TMDBMovieCredits {
        let url = URL(string:
            "https://api.themoviedb.org/3/movie/\(id)/credits?api_key=\(apiKey)"
        )!
        
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(TMDBMovieCredits.self, from: data)
    }
}

// MARK: - ViewModel

@Observable
class MovieFinderViewModel {
    private let repo = TMDBRepository()
    
    var actorInput: String = ""
    var plotInput: String = ""
    var results: [TMDBMovieDetail] = []
    var isLoading = false
    var error: String?

    @MainActor
    func search() async {
        isLoading = true
        results.removeAll()
        error = nil
        
        do {
            let actorFilters = actorInput.lowercased()
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
            
            let plotKeywords = plotInput.lowercased()
                .split(separator: " ")
                .map { String($0) }

            // Combined search query: actors + plot keywords
            let combined = ([actorInput] + plotKeywords).joined(separator: " ")

            let movies = try await repo.searchMovies(query: combined)

            var matched: [TMDBMovieDetail] = []

            for movie in movies {
                let details = try await repo.getMovieDetails(id: movie.id)
                let credits = try await repo.getMovieCredits(id: movie.id)
                
                let allActors = credits.cast.map { $0.name.lowercased() }

                // match actors
                let actorMatch = actorFilters.allSatisfy { filter in
                    allActors.contains(where: { $0.contains(filter) })
                }

                // match plot
                let plot = details.overview.lowercased()
                let plotMatch = plotKeywords.allSatisfy { plot.contains($0) }

                if actorMatch || plotMatch {
                    matched.append(details)
                }
            }

            results = matched
            
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
}

// MARK: - Main View

struct ContentView: View {
    @State private var vm = MovieFinderViewModel()
    
    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                
                TextField("Actors (comma separated)", text: $vm.actorInput)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)
                
                TextField("Plot keywords", text: $vm.plotInput)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)
                
                Button {
                    Task { await vm.search() }
                } label: {
                    Text("Search")
                        .bold()
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.blue)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                        .padding(.horizontal)
                }
                
                if vm.isLoading {
                    ProgressView("Searching...")
                        .padding()
                }
                
                if let error = vm.error {
                    Text(error)
                        .foregroundColor(.red)
                }
                
                List(vm.results, id: \.id) { movie in
                    NavigationLink {
                        MovieDetailView(movie: movie)
                    } label: {
                        HStack {
                            if let path = movie.poster_path,
                               let url = URL(string: "https://image.tmdb.org/t/p/w200\(path)") {
                                AsyncImage(url: url) { img in
                                    img.resizable()
                                } placeholder: {
                                    Color.gray.opacity(0.3)
                                }
                                .frame(width: 60, height: 90)
                                .cornerRadius(8)
                            }
                            
                            VStack(alignment: .leading) {
                                Text(movie.title)
                                    .font(.headline)
                                Text(movie.release_date)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Who Was In That?")
        }
    }
}

// MARK: - Detail View

struct MovieDetailView: View {
    let movie: TMDBMovieDetail
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                
                if let path = movie.poster_path,
                   let url = URL(string: "https://image.tmdb.org/t/p/w500\(path)") {
                    AsyncImage(url: url) { img in
                        img.resizable()
                            .scaledToFit()
                    } placeholder: {
                        Color.gray.opacity(0.2)
                    }
                }
                
                Text(movie.title)
                    .font(.largeTitle)
                    .bold()
                
                Text(movie.overview)
                    .font(.body)
                
                Text("Released: \(movie.release_date)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
            }
            .padding()
        }
        .navigationTitle(movie.title)
    }
}

// MARK: - Preview

#Preview {
    ContentView()
}
