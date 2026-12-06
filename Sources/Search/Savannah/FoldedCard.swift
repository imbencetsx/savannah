/// The page with the sidebar closed (⌘S): still a card, with its gap all
/// round and its rounded corners, as Zen and Arc keep it, and as Search
/// keeps it for a column hidden until the pointer reaches the edge. Search
/// takes the page edge to edge there, square-cornered (ContentView.edgeToEdge).
enum FoldedCard {
    /// Whether the page stays a card while the column is folded away.
    static let keeps = true
}
