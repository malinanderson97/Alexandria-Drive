package main

import (
	"reflect"
	"strings"
	"testing"
)

func TestCleanTerms(t *testing.T) {
	got := cleanTerms("How do I stop the bleeding from a deep cut?", 5)
	want := []string{"stop", "bleeding", "deep", "cut"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got %v want %v", got, want)
	}
	if got := cleanTerms("tourniquet, tourniquet; WOUND", 5); !reflect.DeepEqual(got, []string{"tourniquet", "wound"}) {
		t.Fatalf("got %v", got)
	}
}

func TestArticleParagraphs(t *testing.T) {
	page := `<html><head><style>p{}</style></head><body><header><h1>Water</h1></header>
	<p>Boiling water for one minute kills most bacteria, viruses and protozoa that cause disease.<sup>[1]</sup></p>
	<table><tr><td>Infobox text that should not appear in the excerpt at all.</td></tr></table>
	<p>Short.</p><script>var x = "Boiling is not script text.";</script>
	<ul><li>Chemical disinfection with chlorine or iodine is an alternative when fuel is scarce.</li></ul></body></html>`
	p := articleParagraphs(page)
	if len(p) != 2 {
		t.Fatalf("got %d paragraphs: %q", len(p), p)
	}
	if strings.Contains(strings.Join(p, " "), "[1]") || strings.Contains(strings.Join(p, " "), "Infobox") {
		t.Fatalf("unwanted text kept: %q", p)
	}
}

func TestTrimHistoryStartsWithUser(t *testing.T) {
	msgs := []message{{"user", "a"}, {"assistant", "b"}, {"user", "c"}, {"assistant", "d"}, {"user", "e"}}
	out := trimHistory(msgs, 4, 100)
	if out[0].Role != "user" || out[len(out)-1].Content != "e" {
		t.Fatalf("bad history %v", out)
	}
}

func TestFocusBooks(t *testing.T) {
	books := []book{
		{Name: "wikipedia_en_all_nopic", Title: "Wikipedia"},
		{Name: "interpersonal.stackexchange.com_en_all_2025-10", Title: "Interpersonal Skills Q&A"},
		{Name: "communitybuilding.stackexchange.com_en_all_2025-10", Title: "Community Building Q&A"},
		{Name: "cooking.stackexchange.com_en_all_2025-10", Title: "Cooking Q&A"},
		{Name: "usda-2015_en", Title: "USDA Guide to Home Canning"},
	}
	q := "How do I sort out an argument with my neighbour?"
	words := subjectWords([]string{"neighbor", "dispute", "resolution"}, q)
	got := focusBooks(books, words, 3)
	if !got["interpersonal.stackexchange.com_en_all_2025-10"] {
		t.Fatalf("interpersonal not picked: %v", got)
	}
	if got["cooking.stackexchange.com_en_all_2025-10"] || got["usda-2015_en"] {
		t.Fatalf("unrelated book picked: %v", got)
	}
	if matchesAny(words, medicalStems) {
		t.Fatalf("neighbour question counted as medical")
	}
	if !matchesAny(subjectWords([]string{"burn", "treatment"}, "how to treat a burn"), medicalStems) {
		t.Fatalf("burn question not medical")
	}
	if len(focusBooks(books, subjectWords([]string{"bread"}, "how do I bake bread"), 3)) != 1 {
		t.Fatalf("bread should pick only cooking")
	}
}
