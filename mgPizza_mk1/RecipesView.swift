//
//  RecipesView.swift
//  mgPizza_mk1
//

import SwiftData
import SwiftUI

/// Liste aller gespeicherten Teigrezepte (zum Ausprobieren & Vergleichen).
struct RecipesView: View {
    enum SortMode: String, CaseIterable, Identifiable {
        case newest = "Newest"
        case rating = "Rating"
        var id: String { rawValue }
    }

    enum StyleFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case round = "Round"
        case detroit = "Detroit"
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \RecipeSetupData.createdAt, order: .reverse) private var recipes: [RecipeSetupData]
    @State private var sortMode: SortMode = .newest
    @AppStorage("recipeStyleFilter") private var styleFilter: StyleFilter = .all
    @State private var search = ""
    @State private var templateRecipe: RecipeSetupData?
    @State private var deleting: RecipeSetupData?
    @State private var showsArchive = false
    /// Archivierte Rezepte (UIDs), nur ausgeblendet, nicht gelöscht. Liegt in den Einstellungen, damit die Datenbank unverändert bleibt.
    @AppStorage("recipeArchive") private var archiveText = ""

    private var archived: Set<String> { Set(archiveText.split(separator: ",").map(String.init)) }

    private func isArchived(_ recipe: RecipeSetupData) -> Bool { archived.contains(recipe.uid.uuidString) }

    private func setArchived(_ recipe: RecipeSetupData, _ on: Bool) {
        var set = archived
        if on { set.insert(recipe.uid.uuidString) } else { set.remove(recipe.uid.uuidString) }
        withAnimation { archiveText = set.sorted().joined(separator: ",") }
    }

    private var isShowingTemplate: Binding<Bool> {
        Binding { templateRecipe != nil } set: { if !$0 { templateRecipe = nil } }
    }

    /// Filter (Stil, Suche) und Sortierung; laufende Rezepte immer zuerst
    private func filtered(_ list: [RecipeSetupData]) -> [RecipeSetupData] {
        let text = search.trimmingCharacters(in: .whitespaces)
        let matching = list.filter { recipe in
            switch styleFilter {
            case .all: break
            case .round: if recipe.isDetroit { return false }
            case .detroit: if !recipe.isDetroit { return false }
            }
            guard !text.isEmpty else { return true }
            return [recipe.displayName, recipe.name, recipe.notes].contains { $0.localizedCaseInsensitiveContains(text) }
        }
        switch sortMode {
        case .newest: return matching.filter(\.isActive) + matching.filter { !$0.isActive }
        case .rating: return matching.sorted { ($0.isActive ? 1 : 0, $0.rating) > ($1.isActive ? 1 : 0, $1.rating) }
        }
    }

    var sortedRecipes: [RecipeSetupData] { filtered(recipes.filter { !isArchived($0) || $0.isActive }) }
    var archivedRecipes: [RecipeSetupData] { filtered(recipes.filter { isArchived($0) && !$0.isActive }) }

    var body: some View {
        List {
            Section {
                Picker("Sort", selection: $sortMode) {
                    ForEach(SortMode.allCases) { mode in
                        Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Style", selection: $styleFilter) {
                    ForEach(StyleFilter.allCases) { style in
                        Text(LocalizedStringKey(style.rawValue)).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                if recipes.count > 5 {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Search recipes", text: $search)
                            .autocorrectionDisabled()
                        if !search.isEmpty {
                            Button("Clear", systemImage: "xmark.circle.fill") { search = "" }
                                .labelStyle(.iconOnly).foregroundStyle(.secondary).buttonStyle(.plain)
                        }
                    }
                }
            }

            if recipes.isEmpty {
                ContentUnavailableView {
                    Label("No recipes yet", systemImage: "book")
                } description: {
                    Text("Create one with the + button.")
                } actions: {
                    Button("New dough") { AppRouter.shared.showNewRecipe = true }
                        .buttonStyle(.borderedProminent)
                }
            } else if sortedRecipes.isEmpty && archivedRecipes.isEmpty {
                ContentUnavailableView.search(text: search)
            }
            Section {
                ForEach(sortedRecipes) { recipe in
                    row(recipe, archived: false)
                }
            }
            if !archivedRecipes.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showsArchive) {
                        ForEach(archivedRecipes) { recipe in
                            row(recipe, archived: true)
                        }
                    } label: {
                        Label("Archive (\(archivedRecipes.count))", systemImage: "archivebox")
                    }
                } footer: {
                    Text("Archived recipes are hidden from the list but still count for the pizza counter and the best-rated templates.")
                }
            }
        }
        // sheet(item:) statt isPresented: sonst ist das Rezept beim ersten Öffnen noch nil (leeres Sheet)
        .sheet(item: $templateRecipe) { recipe in
            RecipeContainerView(recipeSetupData: recipe, isShowingNewRecipeView: isShowingTemplate)
        }
        .confirmationDialog("Delete recipe?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
                            titleVisibility: .visible, presenting: deleting) { recipe in
            Button("Delete “\(recipe.displayName)”", role: .destructive) { delete(recipe) }
            if !isArchived(recipe) && !recipe.isActive {
                Button("Archive instead") { setArchived(recipe, true) }
            }
        } message: { _ in
            Text("The recipe is deleted together with its rating, notes and timers. This cannot be undone.")
        }
    }

    private func row(_ recipe: RecipeSetupData, archived: Bool) -> some View {
        NavigationLink {
            RecipeDetailView(recipeData: recipe)
        } label: {
            RecipeRow(recipe: recipe)
        }
        .listRowBackground(recipe.isActive ? Theme.doughBackground : nil)
        .swipeActions(edge: .leading) {
            Button("Use as template", systemImage: "doc.on.doc") {
                templateRecipe = recipe.copyAsTemplate()
            }
            .tint(.blue)
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash") { deleting = recipe }
                .tint(.red)
            if archived {
                Button("Restore", systemImage: "tray.and.arrow.up") { setArchived(recipe, false) }
                    .tint(.gray)
            } else if !recipe.isActive {
                Button("Archive", systemImage: "archivebox") { setArchived(recipe, true) }
                    .tint(.gray)
            }
        }
    }

    private func delete(_ recipe: RecipeSetupData) {
        setArchived(recipe, false)
        withAnimation {
            recipe.stopTimers()
            modelContext.delete(recipe)
        }
        deleting = nil
    }
}

struct RecipeRow: View {
    var recipe: RecipeSetupData

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(recipe.displayName).font(.headline)
                if recipe.isActive {
                    Text("Running")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Color.orange))
                        .foregroundStyle(.white)
                }
                Spacer()
                StarRatingView(rating: .constant(recipe.rating), size: 12)
            }
            Text("\(recipe.isDetroit ? "Detroit " : "")\(Int(recipe.doughBallsCount))× \(Int(recipe.doughWeight)) g · \(Int(recipe.waterRatio)) % water · \(recipe.saltRatio, specifier: "%.1f") % salt")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(Int(recipe.coolTime)) h fridge @ \(Int(recipe.coolTemp)) °C · \(Int(recipe.roomTime)) h room @ \(Int(recipe.roomTemp)) °C")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct StarRatingView: View {
    @Binding var rating: Int
    var size: CGFloat = 24
    var isEditable = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { star in
                Image(systemName: star <= rating ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(star <= rating ? .yellow : .gray)
                    .onTapGesture {
                        if isEditable { rating = (rating == star ? 0 : star) }
                    }
            }
        }
        // VoiceOver: ein Element „Bewertung, 3 von 5 Sternen“, mit Wischen nach oben/unten änderbar
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating")
        .accessibilityValue(Text("\(rating) of 5 stars"))
        .accessibilityAdjustableAction { direction in
            guard isEditable else { return }
            switch direction {
            case .increment: rating = min(rating + 1, 5)
            case .decrement: rating = max(rating - 1, 0)
            @unknown default: break
            }
        }
    }
}

#Preview {
    NavigationStack { RecipesView() }
}
