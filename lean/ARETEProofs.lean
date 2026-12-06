/-
  ARETEProofs.lean

  Self-contained core Lean 4 (no Mathlib, no `sorry`, no `axiom`).
  Main results:
    1. honest_signer_exists, honest_quorum_majority
    2. unified_median_byzantine_validity, conditional_confidence_counterexample
    3. outcome_permutation_invariant
    4. step2_prestige_noninterference, salted_binding_distinct
    5. step2_assessor_skill_provenance
    6. Binary.positive_committee_evidence, Binary.empty_evidence_median_zero

  Machine-checked with Lean 4.36.0 (`lean ARETEProofs.lean`, zero `sorry`, zero custom axioms).
-/

import Std

namespace ARETE

/-! ## Shared counting helpers -/

/-- `cnt p n` is the number of indices `i < n` with `p i = true`. -/
def cnt (p : Nat → Bool) : Nat → Nat
  | 0 => 0
  | n + 1 => cnt p n + (if p n then 1 else 0)

theorem cnt_step (p : Nat → Bool) (n : Nat) : cnt p n ≤ cnt p (n + 1) := by
  show cnt p n ≤ cnt p n + (if p n then 1 else 0)
  exact Nat.le_add_right _ _

theorem cnt_mono (p : Nat → Bool) (a : Nat) : ∀ b, a ≤ b → cnt p a ≤ cnt p b
  | 0, h => by
    have ha : a = 0 := by omega
    subst ha
    exact Nat.le_refl _
  | b + 1, h => by
    by_cases hab : a = b + 1
    · subst hab
      exact Nat.le_refl _
    · have ih := cnt_mono p a b (by omega)
      have hs := cnt_step p b
      omega

/-- If every index in `[a, b)` satisfies `p`, the count grows by at least `b - a`. -/
theorem cnt_all (p : Nat → Bool) (a : Nat) :
    ∀ b, a ≤ b → (∀ i, a ≤ i → i < b → p i = true) → cnt p a + (b - a) ≤ cnt p b
  | 0, h, _ => by
    have ha : a = 0 := by omega
    subst ha
    omega
  | b + 1, h, hall => by
    by_cases hab : a = b + 1
    · subst hab
      omega
    · have ih := cnt_all p a b (by omega) (fun i h1 h2 => hall i h1 (by omega))
      have hb : p b = true := hall b (by omega) (by omega)
      have hs : cnt p (b + 1) = cnt p b + 1 := by simp [cnt, hb]
      omega

/-! ## 1. Honest signer and honest quorum majority -/

/-- Recursive form of `List.Nodup` for oracle IDs. -/
def Distinct : List Nat → Prop
  | [] => True
  | a :: l => a ∉ l ∧ Distinct l

/-- Remove the first occurrence of `a`. -/
def removeOne (a : Nat) : List Nat → List Nat
  | [] => []
  | b :: bs => if b = a then bs else b :: removeOne a bs

theorem length_removeOne (a : Nat) :
    ∀ l : List Nat, a ∈ l → (removeOne a l).length + 1 = l.length
  | [], h => by simp at h
  | b :: bs, h => by
    by_cases hb : b = a
    · have e : removeOne a (b :: bs) = bs := by simp [removeOne, hb]
      simp only [e, List.length_cons] <;> omega
    · have ha : a ∈ bs := by
        simp only [List.mem_cons] at h
        rcases h with h | h
        · exact absurd h.symm hb
        · exact h
      have ih := length_removeOne a bs ha
      have e : removeOne a (b :: bs) = b :: removeOne a bs := by simp [removeOne, hb]
      simp only [e, List.length_cons] <;> omega

theorem mem_removeOne (a x : Nat) (hx : x ≠ a) :
    ∀ l : List Nat, x ∈ l → x ∈ removeOne a l
  | [], h => by simp at h
  | b :: bs, h => by
    have ih := mem_removeOne a x hx bs
    by_cases hb : b = a
    · have e : removeOne a (b :: bs) = bs := by simp [removeOne, hb]
      rw [e]
      simp only [List.mem_cons] at h
      rcases h with h | h
      · exact absurd (h.trans hb) hx
      · exact h
    · have e : removeOne a (b :: bs) = b :: removeOne a bs := by simp [removeOne, hb]
      rw [e]
      simp only [List.mem_cons] at h ⊢
      rcases h with h | h
      · exact Or.inl h
      · exact Or.inr (ih h)

/-- Pigeonhole: a duplicate-free list contained in `m` is no longer than `m`. -/
theorem distinct_length_le :
    ∀ (l m : List Nat), Distinct l → (∀ x, x ∈ l → x ∈ m) → l.length ≤ m.length
  | [], _, _, _ => by simp
  | a :: l, m, hd, hsub => by
    have hd' : a ∉ l ∧ Distinct l := hd
    have ham : a ∈ m := hsub a (by simp)
    have hsub' : ∀ x, x ∈ l → x ∈ removeOne a m := by
      intro x hx
      have hxa : x ≠ a := fun h => hd'.1 (by subst h; exact hx)
      exact mem_removeOne a x hxa m (hsub x (by simp [hx]))
    have ih := distinct_length_le l (removeOne a m) hd'.2 hsub'
    have hlen := length_removeOne a m ham
    simp only [List.length_cons]
    omega

/-- Byzantine members of a list, in order. -/
def byzMembers (isByz : Nat → Bool) : List Nat → List Nat
  | [] => []
  | i :: is => if isByz i then i :: byzMembers isByz is else byzMembers isByz is

/-- Number of Byzantine members. -/
def byzCount (isByz : Nat → Bool) (l : List Nat) : Nat :=
  (byzMembers isByz l).length

/-- Number of honest members. -/
def honestCount (isByz : Nat → Bool) : List Nat → Nat
  | [] => 0
  | i :: is => if isByz i then honestCount isByz is else honestCount isByz is + 1

theorem honest_add_byz (isByz : Nat → Bool) :
    ∀ l : List Nat, honestCount isByz l + byzCount isByz l = l.length
  | [] => rfl
  | i :: is => by
    have ih := honest_add_byz isByz is
    unfold byzCount at ih ⊢
    cases hb : isByz i <;> simp [honestCount, byzMembers, hb] <;> omega

theorem mem_byzMembers (isByz : Nat → Bool) (x : Nat) :
    ∀ l : List Nat, x ∈ byzMembers isByz l → x ∈ l ∧ isByz x = true
  | [], h => by simp [byzMembers] at h
  | i :: is, h => by
    have ih := mem_byzMembers isByz x is
    cases hb : isByz i with
    | false =>
      simp [byzMembers, hb] at h
      have hx := ih h
      exact ⟨by simp [hx.1], hx.2⟩
    | true =>
      simp [byzMembers, hb] at h
      rcases h with h | h
      · subst h
        exact ⟨by simp, hb⟩
      · have hx := ih h
        exact ⟨by simp [hx.1], hx.2⟩

theorem distinct_byzMembers (isByz : Nat → Bool) :
    ∀ l : List Nat, Distinct l → Distinct (byzMembers isByz l)
  | [], _ => by simp [byzMembers, Distinct]
  | i :: is, hd => by
    have hd' : i ∉ is ∧ Distinct is := hd
    have ih := distinct_byzMembers isByz is hd'.2
    cases hb : isByz i with
    | false =>
      have e : byzMembers isByz (i :: is) = byzMembers isByz is := by
        simp [byzMembers, hb]
      rw [e]
      exact ih
    | true =>
      have e : byzMembers isByz (i :: is) = i :: byzMembers isByz is := by
        simp [byzMembers, hb]
      rw [e]
      show i ∉ byzMembers isByz is ∧ Distinct (byzMembers isByz is)
      exact ⟨fun hmem => hd'.1 (mem_byzMembers isByz i is hmem).1, ih⟩

/-- With `n ≥ 3f + 1` oracles, the `n - f` live oracles can always form a `2f + 1` quorum. -/
theorem quorum_available (n f : Nat) (h : 3 * f + 1 ≤ n) : 2 * f + 1 ≤ n - f := by
  omega

/-- Byzantine model: every Byzantine oracle is listed in `B`, and `|B| ≤ f`.
Any duplicate-free signer list of length at least `f + 1` has an honest signer. -/
theorem honest_signer_exists (isByz : Nat → Bool) (B : List Nat) (f : Nat)
    (hB : ∀ i, isByz i = true → i ∈ B) (hf : B.length ≤ f)
    (J : List Nat) (hJ : Distinct J) (hlen : f + 1 ≤ J.length) :
    ∃ i, i ∈ J ∧ isByz i = false := by
  by_cases h : ∃ i, i ∈ J ∧ isByz i = false
  · exact h
  · exfalso
    have hsub : ∀ x, x ∈ J → x ∈ B := by
      intro x hx
      apply hB
      cases hb : isByz x with
      | true => rfl
      | false => exact (h ⟨x, hx, hb⟩).elim
    have hle := distinct_length_le J B hJ hsub
    omega

/-- Any duplicate-free quorum of size at least `2f + 1` has an honest strict majority. -/
theorem honest_quorum_majority (isByz : Nat → Bool) (B : List Nat) (f : Nat)
    (hB : ∀ i, isByz i = true → i ∈ B) (hf : B.length ≤ f)
    (I : List Nat) (hI : Distinct I) (hlen : 2 * f + 1 ≤ I.length) :
    2 * honestCount isByz I > I.length ∧ honestCount isByz I > byzCount isByz I := by
  have hsub : ∀ x, x ∈ byzMembers isByz I → x ∈ B :=
    fun x hx => hB x (mem_byzMembers isByz x I hx).2
  have h1 := distinct_length_le (byzMembers isByz I) B (distinct_byzMembers isByz I hI) hsub
  have h2 := honest_add_byz isByz I
  unfold byzCount at h2 ⊢
  constructor <;> omega

/-! ## 2. Byzantine convex-hull validity of the unified median -/

/-- Setting: `s` is a sorted score list (basis points). `byz j` marks position `j`
as Byzantine, at most `f` positions are Byzantine, and honest positions lie in
`[lo, hi]`. If `s[j] < lo`, positions `0..j` are all Byzantine. -/
theorem lower_tail (s : List Int) (byz : Nat → Bool) (f : Nat) (lo hi : Int)
    (hsorted : ∀ i j, i ≤ j → j < s.length → s.getD i 0 ≤ s.getD j 0)
    (hbyz : cnt byz s.length ≤ f)
    (hhon : ∀ i, i < s.length → byz i = false → lo ≤ s.getD i 0 ∧ s.getD i 0 ≤ hi)
    (j : Nat) (hj : j < s.length) (hlt : s.getD j 0 < lo) : j + 1 ≤ f := by
  have hall : ∀ i, 0 ≤ i → i < j + 1 → byz i = true := by
    intro i _ hi'
    cases hb : byz i with
    | true => rfl
    | false =>
      exfalso
      have h1 := (hhon i (by omega) hb).1
      have h2 := hsorted i j (by omega) hj
      omega
  have h3 := cnt_all byz 0 (j + 1) (Nat.zero_le _) hall
  have h4 := cnt_mono byz (j + 1) s.length (by omega)
  have h5 : cnt byz 0 = 0 := rfl
  omega

/-- If `s[j] > hi`, positions `j..k-1` are all Byzantine. -/
theorem upper_tail (s : List Int) (byz : Nat → Bool) (f : Nat) (lo hi : Int)
    (hsorted : ∀ i j, i ≤ j → j < s.length → s.getD i 0 ≤ s.getD j 0)
    (hbyz : cnt byz s.length ≤ f)
    (hhon : ∀ i, i < s.length → byz i = false → lo ≤ s.getD i 0 ∧ s.getD i 0 ≤ hi)
    (j : Nat) (hj : j < s.length) (hgt : hi < s.getD j 0) : s.length - j ≤ f := by
  have hall : ∀ i, j ≤ i → i < s.length → byz i = true := by
    intro i h1 h2
    cases hb : byz i with
    | true => rfl
    | false =>
      exfalso
      have h3 := (hhon i h2 hb).2
      have h4 := hsorted j i h1 h2
      omega
  have h5 := cnt_all byz j s.length (by omega) hall
  omega

/-- A position with more than `f` entries at or below it and more than `f`
entries at or above it lies in the honest range `[lo, hi]`. -/
theorem mid_in_hull (s : List Int) (byz : Nat → Bool) (f : Nat) (lo hi : Int)
    (hsorted : ∀ i j, i ≤ j → j < s.length → s.getD i 0 ≤ s.getD j 0)
    (hbyz : cnt byz s.length ≤ f)
    (hhon : ∀ i, i < s.length → byz i = false → lo ≤ s.getD i 0 ∧ s.getD i 0 ≤ hi) :
    ∀ j, j < s.length → f < j + 1 → f < s.length - j →
      lo ≤ s.getD j 0 ∧ s.getD j 0 ≤ hi := by
  intro j hj hlow hup
  constructor
  · by_cases h : s.getD j 0 < lo
    · have := lower_tail s byz f lo hi hsorted hbyz hhon j hj h
      omega
    · omega
  · by_cases h : hi < s.getD j 0
    · have := upper_tail s byz f lo hi hsorted hbyz hhon j hj h
      omega
    · omega

/-- Unified-median validity for `k ≥ 2f + 1` sorted scores with at most `f`
Byzantine entries (so at least one honest entry exists).
Odd `k = 2m + 1`: `s[m] ∈ [lo, hi]`.
Even `k = 2m`: `s[m-1], s[m] ∈ [lo, hi]`, so `2lo ≤ s[m-1] + s[m] ≤ 2hi`. -/
theorem unified_median_byzantine_validity (s : List Int) (byz : Nat → Bool) (f : Nat)
    (lo hi : Int)
    (hsorted : ∀ i j, i ≤ j → j < s.length → s.getD i 0 ≤ s.getD j 0)
    (hbyz : cnt byz s.length ≤ f)
    (hhon : ∀ i, i < s.length → byz i = false → lo ≤ s.getD i 0 ∧ s.getD i 0 ≤ hi)
    (hk : 2 * f + 1 ≤ s.length) :
    (∀ m, s.length = 2 * m + 1 → lo ≤ s.getD m 0 ∧ s.getD m 0 ≤ hi) ∧
    (∀ m, s.length = 2 * m →
      (lo ≤ s.getD (m - 1) 0 ∧ s.getD (m - 1) 0 ≤ hi) ∧
      (lo ≤ s.getD m 0 ∧ s.getD m 0 ≤ hi) ∧
      (2 * lo ≤ s.getD (m - 1) 0 + s.getD m 0 ∧
        s.getD (m - 1) 0 + s.getD m 0 ≤ 2 * hi)) := by
  have win := mid_in_hull s byz f lo hi hsorted hbyz hhon
  refine ⟨fun m hm => win m (by omega) (by omega) (by omega), fun m hm => ?_⟩
  obtain ⟨a1, a2⟩ := win (m - 1) (by omega) (by omega) (by omega)
  obtain ⟨b1, b2⟩ := win m (by omega) (by omega) (by omega)
  exact ⟨⟨a1, a2⟩, ⟨b1, b2⟩, by omega, by omega⟩

/-- Twice the median of a sorted list: `2 * s[m]` (odd) or `s[m-1] + s[m]` (even).
Doubling keeps the even-case midpoint exact. -/
def twiceMedian (s : List Int) : Int :=
  if s.length % 2 = 1 then 2 * s.getD (s.length / 2) 0
  else s.getD (s.length / 2 - 1) 0 + s.getD (s.length / 2) 0

/-- Corollary: the doubled unified median lies in `[2lo, 2hi]`. -/
theorem twiceMedian_in_hull (s : List Int) (byz : Nat → Bool) (f : Nat) (lo hi : Int)
    (hsorted : ∀ i j, i ≤ j → j < s.length → s.getD i 0 ≤ s.getD j 0)
    (hbyz : cnt byz s.length ≤ f)
    (hhon : ∀ i, i < s.length → byz i = false → lo ≤ s.getD i 0 ∧ s.getD i 0 ≤ hi)
    (hk : 2 * f + 1 ≤ s.length) :
    2 * lo ≤ twiceMedian s ∧ twiceMedian s ≤ 2 * hi := by
  have hv := unified_median_byzantine_validity s byz f lo hi hsorted hbyz hhon hk
  unfold twiceMedian
  by_cases hpar : s.length % 2 = 1
  · simp only [hpar, ↓reduceIte]
    obtain ⟨h1, h2⟩ := hv.1 (s.length / 2) (by omega)
    constructor <;> omega
  · simp only [hpar, ↓reduceIte]
    obtain ⟨_, _, h3, h4⟩ := hv.2 (s.length / 2) (by omega)
    exact ⟨h3, h4⟩

/-! ### Conditional Eq. (7) counterexample (n = 4, f = 1, |I| = 3) -/

/-- Insertion into a sorted integer list. -/
def insertInt (x : Int) : List Int → List Int
  | [] => [x]
  | y :: ys => if x ≤ y then x :: y :: ys else y :: insertInt x ys

/-- Insertion sort on integers. -/
def sortInt : List Int → List Int
  | [] => []
  | x :: xs => insertInt x (sortInt xs)

/-- Support for `y = true` on the per-mille scale of the example:
label `true` keeps its score, label `false` maps to `1000 - score`. -/
def supportTrue (o : Bool × Int) : Int := if o.1 then o.2 else 1000 - o.2

/-- Strict-majority label. -/
def majorityLabel (l : List (Bool × Int)) : Bool :=
  decide (l.length < 2 * (l.filter (fun o => o.1)).length)

/-- Doubled median over only the observations whose label equals `y`. -/
def conditionalTwiceMedian (y : Bool) (l : List (Bool × Int)) : Int :=
  twiceMedian (sortInt ((l.filter (fun o => o.1 == y)).map (fun o => o.2)))

/-- Doubled median of the support values over the full quorum. -/
def unifiedTwiceMedian (l : List (Bool × Int)) : Int :=
  twiceMedian (sortInt (l.map supportTrue))

def exHonest : List (Bool × Int) := [(false, 900), (true, 510)]
def exByz : List (Bool × Int) := [(true, 1000)]
def exQuorum : List (Bool × Int) := exHonest ++ exByz

/-- Honest support is `[100, 510]`. The majority label is `true`. The conditional
median over `y = true` is `(510 + 1000) / 2 = 755 > 510`, outside the honest
range. The unified median over `[100, 510, 1000]` is `510 ≤ 510`. -/
theorem conditional_confidence_counterexample :
    exQuorum.length = 2 * 1 + 1 ∧ 3 * 1 + 1 ≤ 4 ∧
    majorityLabel exQuorum = true ∧
    exHonest.map supportTrue = [100, 510] ∧
    conditionalTwiceMedian true exQuorum = 2 * 755 ∧
    conditionalTwiceMedian true exQuorum > 2 * 510 ∧
    unifiedTwiceMedian exQuorum = 2 * 510 ∧
    unifiedTwiceMedian exQuorum ≤ 2 * 510 := by
  decide

/-! ## 3. Cross-node outcome determinism -/

/-- An attributed observation. -/
structure AttrObs where
  oracleId : Nat
  label : Bool
  scoreBp : Int

/-- Oracle IDs are pairwise distinct. -/
def UniqueIds : List AttrObs → Prop
  | [] => True
  | o :: os => (∀ p ∈ os, p.oracleId ≠ o.oracleId) ∧ UniqueIds os

/-- Strictly increasing by `oracleId`. -/
def StrictSortedById : List AttrObs → Prop
  | [] => True
  | o :: os => (∀ p ∈ os, o.oracleId < p.oracleId) ∧ StrictSortedById os

/-- Insert by `oracleId`. -/
def insertById (o : AttrObs) : List AttrObs → List AttrObs
  | [] => [o]
  | p :: ps => if o.oracleId < p.oracleId then o :: p :: ps else p :: insertById o ps

/-- Canonical order: insertion sort by `oracleId`. -/
def canon : List AttrObs → List AttrObs
  | [] => []
  | o :: os => insertById o (canon os)

theorem mem_insertById (o x : AttrObs) :
    ∀ l : List AttrObs, x ∈ insertById o l ↔ x = o ∨ x ∈ l
  | [] => by simp [insertById]
  | p :: ps => by
    have ih := mem_insertById o x ps
    by_cases h : o.oracleId < p.oracleId
    · have e : insertById o (p :: ps) = o :: p :: ps := by simp [insertById, h]
      rw [e]
      exact List.mem_cons
    · have e : insertById o (p :: ps) = p :: insertById o ps := by simp [insertById, h]
      simp only [e, List.mem_cons, ih]
      constructor
      · intro hx
        rcases hx with hx | hx | hx
        · exact Or.inr (Or.inl hx)
        · exact Or.inl hx
        · exact Or.inr (Or.inr hx)
      · intro hx
        rcases hx with hx | hx | hx
        · exact Or.inr (Or.inl hx)
        · exact Or.inl hx
        · exact Or.inr (Or.inr hx)

theorem sorted_insertById (o : AttrObs) :
    ∀ l : List AttrObs, StrictSortedById l → (∀ p ∈ l, p.oracleId ≠ o.oracleId) →
      StrictSortedById (insertById o l)
  | [], _, _ => by
    show (∀ q ∈ ([] : List AttrObs), o.oracleId < q.oracleId) ∧ StrictSortedById []
    exact ⟨fun q hq => by simp at hq, True.intro⟩
  | p :: ps, hs, hfresh => by
    have hs' : (∀ q ∈ ps, p.oracleId < q.oracleId) ∧ StrictSortedById ps := hs
    have hp : p.oracleId ≠ o.oracleId := hfresh p (by simp)
    by_cases h : o.oracleId < p.oracleId
    · have e : insertById o (p :: ps) = o :: p :: ps := by simp [insertById, h]
      rw [e]
      show (∀ q ∈ p :: ps, o.oracleId < q.oracleId) ∧ StrictSortedById (p :: ps)
      refine ⟨?_, hs⟩
      intro q hq
      simp only [List.mem_cons] at hq
      rcases hq with hq | hq
      · rw [hq]
        exact h
      · exact Nat.lt_trans h (hs'.1 q hq)
    · have e : insertById o (p :: ps) = p :: insertById o ps := by simp [insertById, h]
      rw [e]
      have hlt : p.oracleId < o.oracleId := by omega
      have hrest : ∀ q ∈ ps, q.oracleId ≠ o.oracleId :=
        fun q hq => hfresh q (by simp [hq])
      show (∀ q ∈ insertById o ps, p.oracleId < q.oracleId) ∧
        StrictSortedById (insertById o ps)
      refine ⟨?_, sorted_insertById o ps hs'.2 hrest⟩
      intro q hq
      rcases (mem_insertById o q ps).mp hq with hq' | hq'
      · rw [hq']
        exact hlt
      · exact hs'.1 q hq'

theorem mem_canon (x : AttrObs) : ∀ l : List AttrObs, x ∈ canon l ↔ x ∈ l
  | [] => by simp [canon]
  | o :: os => by
    have ih := mem_canon x os
    simp only [canon, mem_insertById, ih, List.mem_cons]

theorem sorted_canon : ∀ l : List AttrObs, UniqueIds l → StrictSortedById (canon l)
  | [], _ => by simp [canon, StrictSortedById]
  | o :: os, hu => by
    have hu' : (∀ p ∈ os, p.oracleId ≠ o.oracleId) ∧ UniqueIds os := hu
    show StrictSortedById (insertById o (canon os))
    exact sorted_insertById o (canon os) (sorted_canon os hu'.2)
      (fun p hp => hu'.1 p ((mem_canon p os).mp hp))

/-- Two lists strictly sorted by `oracleId` with the same members are equal. -/
theorem sorted_ext : ∀ l1 l2 : List AttrObs,
    StrictSortedById l1 → StrictSortedById l2 → (∀ x, x ∈ l1 ↔ x ∈ l2) → l1 = l2
  | [], [], _, _, _ => rfl
  | [], b :: _, _, _, h => by
    have hb := (h b).mpr (by simp)
    simp at hb
  | a :: _, [], _, _, h => by
    have ha := (h a).mp (by simp)
    simp at ha
  | a :: as, b :: bs, s1, s2, h => by
    have s1' : (∀ q ∈ as, a.oracleId < q.oracleId) ∧ StrictSortedById as := s1
    have s2' : (∀ q ∈ bs, b.oracleId < q.oracleId) ∧ StrictSortedById bs := s2
    have hab : a = b := by
      have ha : a ∈ b :: bs := (h a).mp (by simp)
      have hb : b ∈ a :: as := (h b).mpr (by simp)
      simp only [List.mem_cons] at ha hb
      rcases ha with ha | ha
      · exact ha
      · rcases hb with hb | hb
        · exact hb.symm
        · exfalso
          have h1 := s2'.1 a ha
          have h2 := s1'.1 b hb
          omega
    have htail : ∀ x, x ∈ as ↔ x ∈ bs := by
      intro x
      constructor
      · intro hx
        have hx' : x ∈ b :: bs := (h x).mp (by simp [hx])
        simp only [List.mem_cons] at hx'
        rcases hx' with hx' | hx'
        · rw [hx', ← hab] at hx
          exact absurd (s1'.1 a hx) (Nat.lt_irrefl _)
        · exact hx'
      · intro hx
        have hx' : x ∈ a :: as := (h x).mpr (by simp [hx])
        simp only [List.mem_cons] at hx'
        rcases hx' with hx' | hx'
        · rw [hx', hab] at hx
          exact absurd (s2'.1 b hx) (Nat.lt_irrefl _)
        · exact hx'
    rw [hab, sorted_ext as bs s1'.2 s2'.2 htail]

/-- Same observations with unique IDs give the same canonical list. -/
theorem canon_eq_of_same_members (l1 l2 : List AttrObs)
    (hu1 : UniqueIds l1) (hu2 : UniqueIds l2) (h : ∀ x, x ∈ l1 ↔ x ∈ l2) :
    canon l1 = canon l2 :=
  sorted_ext (canon l1) (canon l2) (sorted_canon l1 hu1) (sorted_canon l2 hu2)
    (fun x => (mem_canon x l1).trans ((h x).trans (mem_canon x l2).symm))

/-- Any deterministic outcome of the canonical quantized observations is
independent of arrival order when both nodes hold the same observations. -/
theorem outcome_order_invariant {Q R : Type} (quantize : AttrObs → Q)
    (computeOutcome : List Q → R) (l1 l2 : List AttrObs)
    (hu1 : UniqueIds l1) (hu2 : UniqueIds l2) (h : ∀ x, x ∈ l1 ↔ x ∈ l2) :
    computeOutcome ((canon l1).map quantize) = computeOutcome ((canon l2).map quantize) := by
  rw [canon_eq_of_same_members l1 l2 hu1 hu2 h]

/-- Permutation form: P2P arrival order does not change the outcome. -/
theorem outcome_permutation_invariant {Q R : Type} (quantize : AttrObs → Q)
    (computeOutcome : List Q → R) (l1 l2 : List AttrObs)
    (hu1 : UniqueIds l1) (hu2 : UniqueIds l2) (hp : l1.Perm l2) :
    computeOutcome ((canon l1).map quantize) = computeOutcome ((canon l2).map quantize) :=
  outcome_order_invariant quantize computeOutcome l1 l2 hu1 hu2 (fun _ => hp.mem_iff)

/-! ## 4. Step-2 prestige non-interference and salted holder binding -/

/-- A verifiable presentation. -/
structure Presentation where
  verifiedSkillURIs : List String
  issuerPrestige : String
  holderPII : String
  holderDID : String

/-- Step 2 sees only the verified skill URIs. -/
def step2Project (vp : Presentation) : List String := vp.verifiedSkillURIs

/-- Equal skill URIs give equal Step-2 observations, whatever the prestige,
PII or DID fields contain. -/
theorem step2_prestige_noninterference {Obs : Type}
    (aica : String → List String → Obs) (S : String) (vp1 vp2 : Presentation)
    (h : vp1.verifiedSkillURIs = vp2.verifiedSkillURIs) :
    aica S (step2Project vp1) = aica S (step2Project vp2) :=
  congrArg (aica S) h

/-- Changing only `issuerPrestige` and `holderPII` leaves Step 2 unchanged. -/
theorem step2_ignores_prestige_and_pii {Obs : Type}
    (aica : String → List String → Obs) (S : String) (vp : Presentation) (p pii : String) :
    aica S (step2Project vp) =
      aica S (step2Project { vp with issuerPrestige := p, holderPII := pii }) :=
  rfl

/-! ### Step-2 skill provenance with an explicit issuer allowlist -/

/-- The issuer DID and skill claims returned together by credential verification. -/
structure AuthenticatedSkillClaims where
  issuerDid : String
  skillUris : List String

structure EscoSkill where
  uri : String
  label : String

def approvedSkillUris {Credential : Type} (verify : Credential → Option AuthenticatedSkillClaims)
    (approvedIssuers : List String) (credential : Credential) : List String :=
  match verify credential with
  | none => []
  | some claims => if claims.issuerDid ∈ approvedIssuers then claims.skillUris else []

def resolveEscoSkill (catalogue : List EscoSkill) (uri : String) : Option EscoSkill :=
  catalogue.find? (fun skill => skill.uri == uri)

def step2AssessorSkills {Credential : Type} (verify : Credential → Option AuthenticatedSkillClaims)
    (approvedIssuers : List String) (catalogue : List EscoSkill)
    (submitted : List Credential) : List EscoSkill :=
  let uris := submitted.flatMap (approvedSkillUris verify approvedIssuers)
  uris.eraseDups.filterMap (resolveEscoSkill catalogue)

theorem approved_skill_uri_source {Credential : Type}
    (verify : Credential → Option AuthenticatedSkillClaims) (approvedIssuers : List String)
    (credential : Credential) (uri : String)
    (selected : uri ∈ approvedSkillUris verify approvedIssuers credential) :
    ∃ claims, verify credential = some claims ∧
      claims.issuerDid ∈ approvedIssuers ∧ uri ∈ claims.skillUris := by
  cases checked : verify credential with
  | none => simp [approvedSkillUris, checked] at selected
  | some claims =>
    by_cases issuerApproved : claims.issuerDid ∈ approvedIssuers <;>
      simp [approvedSkillUris, checked, issuerApproved] at selected
    exact ⟨claims, rfl, issuerApproved, selected⟩

/-- Every selected entry comes from the catalogue and from claims authenticated by the
verifier. The verifier's soundness and the catalogue's authority are inputs to this model. -/
theorem step2_assessor_skill_provenance {Credential : Type}
    (verify : Credential → Option AuthenticatedSkillClaims)
    (authenticates : Credential → AuthenticatedSkillClaims → Prop)
    (verifierSound : ∀ credential claims, verify credential = some claims →
      authenticates credential claims)
    (approvedIssuers : List String) (catalogue : List EscoSkill)
    (submitted : List Credential) (skill : EscoSkill)
    (sent : skill ∈ step2AssessorSkills verify approvedIssuers catalogue submitted) :
    skill ∈ catalogue ∧ (∃ credential ∈ submitted, ∃ claims,
      verify credential = some claims ∧ authenticates credential claims ∧
      claims.issuerDid ∈ approvedIssuers ∧ skill.uri ∈ claims.skillUris ∧
      resolveEscoSkill catalogue skill.uri = some skill) := by
  obtain ⟨uri, claimed, resolved⟩ := List.mem_filterMap.mp sent
  obtain ⟨credential, submittedCredential, fromCredential⟩ := List.mem_flatMap.mp (List.mem_eraseDups.mp claimed)
  obtain ⟨claims, checked, approved, claim⟩ := approved_skill_uri_source verify approvedIssuers credential uri fromCredential
  obtain rfl := beq_iff_eq.mp (List.find?_some (p := fun entry : EscoSkill => entry.uri == uri) resolved)
  exact ⟨List.mem_of_find?_eq_some resolved, credential, submittedCredential, claims,
    checked, verifierSound credential claims checked, approved, claim, resolved⟩

/-- Injective hash model. -/
def InjectiveHash {D : Type} (H : String × Nat → D) : Prop :=
  ∀ a b, H a = H b → a = b

/-- Salted commitment to a holder DID. -/
def saltedCommit {D : Type} (H : String × Nat → D) (did : String) (nonce : Nat) : D :=
  H (did, nonce)

/-- Distinct nonces give distinct commitments to the same DID. -/
theorem salted_binding_distinct {D : Type} (H : String × Nat → D) (hH : InjectiveHash H)
    (did : String) (nonce1 nonce2 : Nat) (hne : nonce1 ≠ nonce2) :
    saltedCommit H did nonce1 ≠ saltedCommit H did nonce2 := by
  intro hc
  have hpair := hH (did, nonce1) (did, nonce2) hc
  exact hne (congrArg Prod.snd hpair)

/-! ## 6. Credential witnesses for the binary, equally weighted committee

The inputs to assessment are a parsed neural reply or the alias-resolved ESCO terms
extracted from the statement. Scores and taxonomy coverage use exact rationals. -/

namespace Binary

abbrev Parents := String → List String

def twoHops (parents : Parents) (uri : String) : List String :=
  (parents uri).flatMap parents

/-- In the depth-two scorer a direct path from a supplied skill has priority.
Otherwise the statement term and supplied skill can meet at a common ancestor. -/
def matchTiers (parents : Parents) (term : String) : List (Nat × (EscoSkill → Bool)) :=
  [(0, fun s => s.uri == term), (1, fun s => (parents s.uri).contains term),
   (2, fun s => (twoHops parents s.uri).contains term), (1, fun s => (parents term).contains s.uri),
   (2, fun s => (twoHops parents term).contains s.uri ||
     (parents term).any (fun ancestor => (parents s.uri).contains ancestor))]

def termMatch (parents : Parents) (term : String) (skills : List EscoSkill) :
    Option (EscoSkill × Nat) :=
  (matchTiers parents term).findSome? fun (depth, accepts) =>
    (skills.find? accepts).map fun skill => (skill, depth)

theorem termMatch_source {parents : Parents} {term : String} {skills : List EscoSkill}
    {skill : EscoSkill} {depth : Nat} (h : termMatch parents term skills = some (skill, depth)) :
    skill ∈ skills ∧ ∃ accepts, (depth, accepts) ∈ matchTiers parents term ∧ accepts skill = true := by
  obtain ⟨⟨d, accepts⟩, tier, found⟩ := List.exists_of_findSome?_eq_some h
  obtain ⟨s, selected, eq⟩ := Option.map_eq_some_iff.mp found
  cases eq
  exact ⟨List.mem_of_find?_eq_some selected, accepts, tier, List.find?_some selected⟩

def citedSkill (skills : List EscoSkill) : Nat → Option EscoSkill
  | 0 => none
  | i + 1 => skills[i]?

inductive Reply where
  | neural (positive : Bool) (rawSupport : Rat) (indices : List Nat)
  | nesta (terms : List String)

def neuralScore (positive : Bool) (raw : Rat) (used : List EscoSkill) : Rat :=
  if used.isEmpty then 0 else
    let bounded := max 0 (min 1 raw)
    if positive then max (1/2) bounded else min (49/100) bounded

def coverage (hits : List (EscoSkill × Nat)) (terms : Nat) : Rat :=
  if terms = 0 then 0 else (hits.map fun hit => (1 : Rat) / (1 + hit.2)).sum / terms

def localScore (parents : Parents) (skills : List EscoSkill) : Reply → Rat
  | .neural positive raw indices => neuralScore positive raw (indices.filterMap (citedSkill skills))
  | .nesta terms => coverage (terms.filterMap fun term => termMatch parents term skills) terms.length

/-- Evidence must be a citation in this reply or a match that actually supplied
a summand of coverage, including indirect matches with no exact URI citation. -/
def Used (parents : Parents) (skills : List EscoSkill) (skill : EscoSkill) : Reply → Prop
  | .neural positive _ indices =>
    positive = true ∧ ∃ i ∈ indices, citedSkill skills i = some skill
  | .nesta terms => ∃ term ∈ terms, ∃ depth, termMatch parents term skills = some (skill, depth)

private theorem cited_mem {skills : List EscoSkill} {i : Nat} {s : EscoSkill}
    (h : citedSkill skills i = some s) : s ∈ skills := by
  cases i with
  | zero => contradiction
  | succ i => exact List.mem_of_getElem? h

theorem local_positive_evidence (parents : Parents) (skills : List EscoSkill) (reply : Reply)
    (pos : (1:Rat)/2 ≤ localScore parents skills reply) :
    ∃ skill ∈ skills, Used parents skills skill reply := by
  cases reply with
  | neural positive raw indices =>
    change (1:Rat)/2 ≤ neuralScore positive raw _ at pos
    cases h : indices.filterMap (citedSkill skills) with
    | nil => simp [neuralScore, h] at pos; grind
    | cons s rest =>
      have selected : s ∈ indices.filterMap (citedSkill skills) := by simp [h]
      obtain ⟨i, member, cit⟩ := List.mem_filterMap.mp selected
      cases positive with
      | false => simp [neuralScore, h] at pos; grind
      | true => exact ⟨s, cited_mem cit, rfl, i, member, cit⟩
  | nesta terms =>
    change (1:Rat)/2 ≤ coverage _ terms.length at pos
    cases h : terms.filterMap (fun term => termMatch parents term skills) with
    | nil => simp [coverage, h] at pos; grind
    | cons hit rest =>
      have selected : hit ∈ terms.filterMap (fun term => termMatch parents term skills) := by simp [h]
      obtain ⟨term, member, found⟩ := List.mem_filterMap.mp selected
      exact ⟨hit.1, (termMatch_source found).1, term, member, hit.2, found⟩

@[simp] theorem localScore_empty (parents : Parents) (reply : Reply) : localScore parents [] reply = 0 := by
  have noCitation (i : Nat) : citedSkill [] i = none := by cases i <;> simp [citedSkill]
  have noMatch (term : String) : termMatch parents term [] = none := by simp [termMatch]
  have noHits (terms : List String) : terms.filterMap (fun term => termMatch parents term []) = [] :=
    List.filterMap_eq_nil_iff.mpr (fun term _ => noMatch term)
  cases reply <;> simp [localScore, neuralScore, coverage, noCitation, noHits, Rat.div_def]

def rank (score : Nat → Rat) (ids : List Nat) : List Nat :=
  ids.mergeSort fun i j => decide (score i ≤ score j)

def scoreAt (score : Nat → Rat) (ids : List Nat) (i : Nat) : Rat :=
  (ids[i]?.map score).getD 0

@[simp] private theorem scoreAt_index {score : Nat → Rat} {ids : List Nat} {i : Nat}
    (hi : i < ids.length) : scoreAt score ids i = score ids[i] := by
  simp [scoreAt, List.getElem?_eq_getElem hi]

def middleMean (score : Nat → Rat) (ids : List Nat) : Rat :=
  (scoreAt score ids ((ids.length - 1)/2) + scoreAt score ids (ids.length/2)) / 2

def committeeMedian (score : Nat → Rat) (ids : List Nat) : Rat := middleMean score (rank score ids)

private theorem rank_ordered (score : Nat → Rat) (ids : List Nat) :
    (rank score ids).Pairwise (fun i j => score i ≤ score j) := by
  have sorted := List.pairwise_mergeSort (le := fun i j => decide (score i ≤ score j))
    (by intro a b c; simp; exact Rat.le_trans) (by intro a b; simp; grind) ids
  simpa [rank] using sorted

private theorem scoreAt_mono {score : Nat → Rat} {ids : List Nat}
    (ordered : ids.Pairwise (fun i j => score i ≤ score j)) {i j : Nat}
    (hij : i ≤ j) (hj : j < ids.length) : scoreAt score ids i ≤ scoreAt score ids j := by
  have hi : i < ids.length := by omega
  rw [scoreAt_index hi, scoreAt_index hj]
  rcases Nat.eq_or_lt_of_le hij with rfl | lt
  · exact Rat.le_refl
  · exact List.pairwise_iff_getElem.mp ordered i j hi hj lt

private theorem drop_scores_ge {score : Nat → Rat} {ids : List Nat}
    (ordered : ids.Pairwise (fun i j => score i ≤ score j)) {k id : Nat}
    (member : id ∈ ids.drop k) : scoreAt score ids k ≤ score id := by
  obtain ⟨j, hj, rfl⟩ := List.mem_drop_iff_getElem.mp member
  have inBounds : k + j < ids.length := by omega
  simpa only [scoreAt_index inBounds] using scoreAt_mono ordered (Nat.le_add_right k j) inBounds

private theorem take_scores_le {score : Nat → Rat} {ids : List Nat}
    (ordered : ids.Pairwise (fun i j => score i ≤ score j)) {k id : Nat}
    (hk : k < ids.length) (member : id ∈ ids.take (k+1)) : score id ≤ scoreAt score ids k := by
  obtain ⟨j, hj, rfl⟩ := List.mem_take_iff_getElem.mp member
  have hj' : j < ids.length := by omega
  simpa [scoreAt_index hj'] using scoreAt_mono ordered (show j ≤ k by omega) hk

private theorem ranked_positive_witnesses {score : Nat → Rat} {ids : List Nat} {f : Nat}
    (byz : Nat → Bool) (ordered : ids.Pairwise (fun i j => score i ≤ score j))
    (budget : ids.countP byz ≤ f) (quorum : 2*f+1 ≤ ids.length)
    (positive : (1:Rat)/2 ≤ middleMean score ids) :
    ∃ witnesses : List Nat, witnesses.Sublist ids ∧ (ids.length+1)/2-f ≤ witnesses.length ∧
      ∀ id ∈ witnesses, byz id = false ∧ (1:Rat)/2 ≤ score id := by
  let suffix := ids.drop (ids.length/2)
  let honest := fun id => decide (¬byz id = true)
  have upper := scoreAt_mono ordered (show (ids.length-1)/2 ≤ ids.length/2 by omega) (by omega)
  unfold middleMean at positive
  have high : (1:Rat)/2 ≤ scoreAt score ids (ids.length/2) := by grind
  have sub : suffix.Sublist ids := List.drop_sublist _ _
  refine ⟨suffix.filter honest, List.filter_sublist.trans sub, ?_, ?_⟩
  · have split := List.length_eq_countP_add_countP (l := suffix) byz
    have faults := sub.countP_le (p := byz)
    have len : suffix.length = ids.length - ids.length/2 := List.length_drop
    rw [← List.countP_eq_length_filter]
    change (ids.length+1)/2-f ≤ suffix.countP (fun id => decide (¬byz id = true))
    omega
  · intro id member
    obtain ⟨inSuffix, honestId⟩ := List.mem_filter.mp member
    exact ⟨by simpa [honest] using honestId, Rat.le_trans high (drop_scores_ge ordered inSuffix)⟩

/-- In a strict honest majority of zeros, each central rank is zero, even when
Byzantine scores are arbitrary rationals outside the normal support range. -/
private theorem central_rank_zero {score : Nat → Rat} {ids : List Nat} {k f : Nat}
    (byz : Nat → Bool) (ordered : ids.Pairwise (fun i j => score i ≤ score j))
    (budget : ids.countP byz ≤ f) (zero : ∀ i ∈ ids, byz i = false → score i = 0)
    (hk : k < ids.length) (left : f < k+1) (right : f < ids.length-k) :
    scoreAt score ids k = 0 := by
  have honestIn (part : List Nat) (sub : part.Sublist ids) (large : f < part.length) :
      ∃ i ∈ part, byz i = false := by
    apply Classical.byContradiction
    intro none
    have allFaults : part.countP byz = part.length := List.countP_eq_length.mpr (by
      intro i hi; cases b : byz i <;> simp_all)
    have := sub.countP_le (p := byz)
    omega
  have pre := List.take_sublist (k+1) ids
  have post := List.drop_sublist k ids
  obtain ⟨i, hi, bi⟩ := honestIn _ pre (by simp [List.length_take]; omega)
  obtain ⟨j, hj, bj⟩ := honestIn _ post (by simpa using right)
  have lower := take_scores_le ordered hk hi
  have upper := drop_scores_ge ordered hj
  rw [zero i (pre.subset hi) bi] at lower
  rw [zero j (post.subset hj) bj] at upper
  exact Rat.le_antisymm upper lower

/-- One request. Verifiers may differ by oracle. Each vote refers to the same
submitted credentials, authoritative catalogue, and statement under assessment. -/
structure Request (Credential : Type) where
  statement : String
  submitted : List Credential
  approved : List String
  catalogue : List EscoSkill
  verify : Nat → Credential → Option AuthenticatedSkillClaims
  authenticates : Credential → AuthenticatedSkillClaims → Prop
  sound : ∀ i c claims, verify i c = some claims → authenticates c claims
  parents : Parents
  reply : Nat → String → Reply

def Request.skills (r : Request C) (i : Nat) : List EscoSkill :=
  step2AssessorSkills (r.verify i) r.approved r.catalogue r.submitted

def Request.support (r : Request C) (i : Nat) : Rat :=
  localScore r.parents (r.skills i) (r.reply i r.statement)

def Request.report (r : Request C) (byz : Nat → Bool) (faultyScore : Nat → Rat) (i : Nat) : Rat :=
  if byz i then faultyScore i else r.support i

/-- Both witnesses concern the same skill: its use by this assessor and the
verified credential whose claims contain the URI that resolves to that entry. -/
def Request.evidence (r : Request C) (i : Nat) : Prop :=
  ∃ skill ∈ r.skills i, Used r.parents (r.skills i) skill (r.reply i r.statement) ∧ skill ∈ r.catalogue ∧
    ∃ c ∈ r.submitted, ∃ claims, r.verify i c = some claims ∧ r.authenticates c claims ∧
      claims.issuerDid ∈ r.approved ∧ skill.uri ∈ claims.skillUris ∧
      resolveEscoSkill r.catalogue skill.uri = some skill

theorem Request.positive_evidence (r : Request C) (i : Nat) (positive : (1:Rat)/2 ≤ r.support i) :
    r.evidence i := by
  obtain ⟨skill, selected, used⟩ := local_positive_evidence _ _ _ positive
  exact ⟨skill, selected, used, step2_assessor_skill_provenance (r.verify i) r.authenticates
    (r.sound i) r.approved r.catalogue r.submitted skill selected⟩

/-- A positive unweighted median supplies at least ceil(q/2)-f distinct honest
oracle witnesses. Byzantine oracles may return arbitrary scores. -/
theorem positive_committee_evidence (r : Request C) (ids : List Nat) (byz : Nat → Bool)
    (faultyScore : Nat → Rat) (f : Nat) (unique : ids.Nodup) (budget : ids.countP byz ≤ f)
    (quorum : 2*f+1 ≤ ids.length) (positive : (1:Rat)/2 ≤ committeeMedian (r.report byz faultyScore) ids) :
    ∃ witnesses : List Nat, witnesses.Nodup ∧ (ids.length+1)/2-f ≤ witnesses.length ∧
      ∀ i ∈ witnesses, i ∈ ids ∧ byz i = false ∧ (1:Rat)/2 ≤ r.support i ∧ r.evidence i := by
  let score := r.report byz faultyScore
  have perm : (rank score ids).Perm ids := List.mergeSort_perm _ _
  obtain ⟨ws, sub, bound, each⟩ := ranked_positive_witnesses byz (rank_ordered score ids)
    (f := f) (by rwa [perm.countP_eq byz]) (by rwa [perm.length_eq]) positive
  refine ⟨ws, sub.nodup (perm.nodup_iff.mpr unique), by rwa [perm.length_eq] at bound, ?_⟩
  intro i hi
  obtain ⟨honest, high⟩ := each i hi
  have localHigh : (1:Rat)/2 ≤ r.support i := by simpa [score, Request.report, honest] using high
  exact ⟨perm.mem_iff.mp (sub.subset hi), honest, localHigh, r.positive_evidence i localHigh⟩

theorem positive_has_honest_evidence (r : Request C) (ids : List Nat) (byz : Nat → Bool)
    (faultyScore : Nat → Rat) (f : Nat) (unique : ids.Nodup) (budget : ids.countP byz ≤ f)
    (quorum : 2*f+1 ≤ ids.length) (positive : (1:Rat)/2 ≤ committeeMedian (r.report byz faultyScore) ids) :
    ∃ i ∈ ids, byz i = false ∧ (1:Rat)/2 ≤ r.support i ∧ r.evidence i := by
  obtain ⟨ws, _, bound, each⟩ := positive_committee_evidence r ids byz faultyScore f unique budget quorum positive
  cases ws with
  | nil => simp at bound; omega
  | cons i rest => exact ⟨i, each i (by simp)⟩

theorem empty_evidence_median_zero (r : Request C) (ids : List Nat) (byz : Nat → Bool)
    (faultyScore : Nat → Rat) (f : Nat) (budget : ids.countP byz ≤ f) (quorum : 2*f+1 ≤ ids.length)
    (empty : ∀ i ∈ ids, byz i = false → r.skills i = []) :
    committeeMedian (r.report byz faultyScore) ids = 0 := by
  let score := r.report byz faultyScore
  let ranked := rank score ids
  have perm : ranked.Perm ids := List.mergeSort_perm _ _
  have len := perm.length_eq
  have ordered := rank_ordered score ids
  have zero (i) (hi : i ∈ ranked) (hb : byz i = false) : score i = 0 := by
    simp [score, Request.report, hb, Request.support, empty i (perm.mem_iff.mp hi) hb]
  have center (k : Nat) := central_rank_zero byz (ids := ranked) (k := k) ordered (f := f)
    (by rwa [perm.countP_eq byz]) zero
  have lo := center (k := (ranked.length-1)/2) (by omega) (by omega) (by omega)
  have hi := center (k := ranked.length/2) (by omega) (by omega) (by omega)
  change (scoreAt score ranked _ + scoreAt score ranked _) / 2 = 0
  rw [lo, hi, Rat.zero_add, Rat.div_def, Rat.zero_mul]

end Binary

end ARETE

/-! ## Axiom audit (expected: only `propext`, `Classical.choice`, `Quot.sound` or a subset) -/

#print axioms ARETE.honest_signer_exists
#print axioms ARETE.honest_quorum_majority
#print axioms ARETE.unified_median_byzantine_validity
#print axioms ARETE.twiceMedian_in_hull
#print axioms ARETE.conditional_confidence_counterexample
#print axioms ARETE.outcome_order_invariant
#print axioms ARETE.outcome_permutation_invariant
#print axioms ARETE.step2_prestige_noninterference
#print axioms ARETE.step2_ignores_prestige_and_pii
#print axioms ARETE.step2_assessor_skill_provenance
#print axioms ARETE.salted_binding_distinct
#print axioms ARETE.Binary.positive_committee_evidence
#print axioms ARETE.Binary.positive_has_honest_evidence
#print axioms ARETE.Binary.empty_evidence_median_zero
