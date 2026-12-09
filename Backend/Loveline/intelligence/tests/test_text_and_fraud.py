import unittest

from intelligence.unionfind import UnionFind, suspicious_clusters


class UnionFindTests(unittest.TestCase):
    def test_groups_and_min_size(self):
        uf = UnionFind()
        for a, b in [(1, 2), (2, 3), (10, 11)]:
            uf.union(a, b)
        uf.find(99)
        self.assertEqual(uf.groups(2), [frozenset({1, 2, 3}), frozenset({10, 11})])
        self.assertEqual(uf.groups(3), [frozenset({1, 2, 3})])

    def test_union_is_idempotent_and_self_link_safe(self):
        uf = UnionFind()
        uf.union(1, 1)
        uf.union(1, 2)
        uf.union(2, 1)
        self.assertEqual(uf.groups(2), [frozenset({1, 2})])

    def test_smaller_tree_is_attached_under_the_larger_root(self):
        uf = UnionFind()
        uf.union(1, 2)
        uf.union(3, 1)
        self.assertEqual(uf.find(3), 1)
        self.assertEqual(uf.find(2), 1)

    def test_long_chain_does_not_recurse(self):
        uf = UnionFind()
        for i in range(50_000):
            uf.union(i, i + 1)
        self.assertEqual(len(uf.groups(2)[0]), 50_001)

    def test_suspicious_clusters_threshold(self):
        links = [(1, 2), (2, 3), (4, 5)]
        self.assertEqual(suspicious_clusters(links, min_size=3), [frozenset({1, 2, 3})])


if __name__ == "__main__":
    unittest.main()
