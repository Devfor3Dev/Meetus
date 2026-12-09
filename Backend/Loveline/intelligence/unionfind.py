"""Regroupe les comptes qui partagent un indice, pour repérer les grappes suspectes."""
from __future__ import annotations

from collections import defaultdict
from collections.abc import Hashable, Iterable


class UnionFind:
    def __init__(self) -> None:
        self._parent: dict[Hashable, Hashable] = {}
        self._size: dict[Hashable, int] = {}

    def find(self, item: Hashable) -> Hashable:
        if item not in self._parent:
            self._parent[item] = item
            self._size[item] = 1
            return item
        root = item
        while self._parent[root] != root:
            root = self._parent[root]
        while self._parent[item] != root:  # Raccourcit le chemin vers la racine.
            self._parent[item], item = root, self._parent[item]
        return root

    def union(self, a: Hashable, b: Hashable) -> None:
        ra, rb = self.find(a), self.find(b)
        if ra == rb:
            return
        if self._size[ra] < self._size[rb]:  # Rattache le plus petit groupe au plus grand.
            ra, rb = rb, ra
        self._parent[rb] = ra
        self._size[ra] += self._size[rb]

    def groups(self, min_size: int = 2) -> list[frozenset[Hashable]]:
        buckets: dict[Hashable, set[Hashable]] = defaultdict(set)
        for item in list(self._parent):
            buckets[self.find(item)].add(item)
        found = [frozenset(members) for members in buckets.values() if len(members) >= min_size]
        return sorted(found, key=lambda g: (-len(g), sorted(map(str, g))))


def suspicious_clusters(
    links: Iterable[tuple[int, int]], min_size: int = 3
) -> list[frozenset[Hashable]]:
    """Chaque lien relie deux comptes qui partagent un indice (appareil, photo ou réseau).

    Les groupes d'au moins `min_size` comptes partent en revue. Dans une résidence, plusieurs étudiants
    peuvent partager le même réseau.
    """
    uf = UnionFind()
    for a, b in links:
        uf.union(a, b)
    return uf.groups(min_size)
