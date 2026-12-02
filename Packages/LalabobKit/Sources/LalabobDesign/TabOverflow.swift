import CoreGraphics

/// Onglets de grilles dans l'en-tête : lesquels restent visibles quand ils ne tiennent pas tous.
///
/// Les onglets visibles sont les premiers, dans l'ordre, en gardant la place du bouton « +N » qui liste les autres.
/// L'onglet affiché reste toujours visible : s'il tombait dans le menu, il prend la place du dernier onglet visible
/// (on retire des onglets à la fin jusqu'à ce qu'il tienne). Calcul pur, testé ; la vue mesure les largeurs.
public enum TabOverflow {
    /// - Parameters:
    ///   - widths: largeur de chaque onglet, dans l'ordre des grilles.
    ///   - spacing: écart entre deux éléments (onglets et bouton « +N »).
    ///   - available: largeur disponible pour les onglets et le bouton « +N ».
    ///   - overflowWidth: largeur du bouton « +N ».
    ///   - selected: index de l'onglet affiché (`nil` ou hors limites : ignoré).
    /// - Returns: les index des onglets visibles, dans l'ordre.
    public static func visibleIndices(
        widths: [CGFloat], spacing: CGFloat, available: CGFloat, overflowWidth: CGFloat, selected: Int?
    ) -> [Int] {
        guard !widths.isEmpty else { return [] }
        let all = widths.reduce(0, +) + spacing * CGFloat(widths.count - 1)
        if all <= available { return Array(widths.indices) }

        let budget = available - overflowWidth - spacing
        var shown: [Int] = []
        var used: CGFloat = 0
        for (index, width) in widths.enumerated() {
            let next = used + (shown.isEmpty ? 0 : spacing) + width
            guard next <= budget else { break }
            shown.append(index)
            used = next
        }

        guard let selected, widths.indices.contains(selected), !shown.contains(selected) else { return shown }
        // Retirer des onglets à la fin jusqu'à ce que l'onglet affiché tienne (il reste seul s'il est trop large).
        let selectedWidth = widths[selected]
        while !shown.isEmpty {
            let prefix = shown.map { widths[$0] }.reduce(0, +) + spacing * CGFloat(shown.count - 1)
            if prefix + spacing + selectedWidth <= budget { break }
            shown.removeLast()
        }
        return (shown + [selected]).sorted()
    }
}
