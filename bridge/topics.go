package main

import "strings"

// Focused books (a Q&A site or library on one subject) are often the best source, but on a
// spinning hard drive there isn't time to search all of them for every question. When the
// question touches a book's subject, that book is searched straight away alongside the core
// books, instead of waiting its turn in the queue.
//
// Each entry: part of the book's file name, then word stems that point to its subject. A stem
// matches the start of a word in the question or search words ("neighb" matches neighbour and
// neighbor).
var topics = []struct {
	book  string
	stems []string
}{
	{"interpersonal", stems("neighb friend argu conflict disput relationship partner roommate flatmate housemate apolog convers rude awkward trust conversation persua talk upset angry anger")},
	{"communitybuilding", stems("community communit volunteer neighb organis organiz meeting group cooperat co-op mutual commune village")},
	{"parenting", stems("child children kid baby babies toddler teen parent son daughter infant newborn")},
	{"money", stems("money cash budget saving savings debt loan bank barter price pay wage income tax")},
	{"economics", stems("econom inflation barter currency market trade supply demand price")},
	{"law", stems("law legal illegal court contract rights lawyer police property tenant landlord crime")},
	{"politics", stems("government politic vote election council democracy leader")},
	{"workplace", stems("job work boss employer employee colleague coworker interview salary career")},
	{"medicalsciences", stems("medic disease symptom drug dose infect wound bleed fever pain")},
	{"outdoors", stems("camp hik wild shelter tent fire forag navigat compass rope tarp")},
	{"gardening", stems("garden grow plant seed soil compost vegetable crop weed prun harvest")},
	{"gardenology", stems("garden grow plant seed soil compost vegetable crop")},
	{"cooking", stems("cook food bread bak recipe meal ferment preserv pickl")},
	{"homebrew", stems("beer brew wine cider mead ferment yeast")},
	{"pets", stems("dog cat pet puppy kitten chicken animal")},
	{"wikivet", stems("vet dog cat chicken goat sheep cattle cow horse pig livestock animal")},
	{"sustainability", stems("sustainab compost recycl rainwater solar off-grid")},
	{"diy", stems("house home wall roof floor plumb pipe leak wiring insulat damp door window")},
	{"electronics", stems("circuit electron battery voltage solder resistor charg inverter")},
	{"mechanics", stems("car engine vehicle brake tyre tire diesel petrol gasoline motor")},
	{"bicycles", stems("bike bicycle cycl puncture chain")},
	{"woodworking", stems("wood timber saw plank carv joint chisel")},
	{"crafts", stems("sew knit craft fabric cloth weav")},
	{"ham.", stems("radio antenna aerial ham frequency morse transmit walkie shortwave")},
	{"chemistry", stems("chemi acid reaction soap bleach")},
	{"biology", stems("biolog cell bacteria")},
	{"physics", stems("physic force energy")},
	{"knots", stems("knot rope tie lash")},
	{"water", stems("water purif filter boil drink")},
	{"canning", stems("can jar preserv")},
	{"s2underground", stems("radio comms communicat signal encrypt")},
}

func stems(s string) []string { return strings.Fields(s) }

// medicalStems decide whether the medical encyclopedias count as core books for a question.
var medicalStems = stems(`medic disease symptom drug dose infect wound bleed fever pain injur burn fractur broken bone
	sick ill vomit diarrh poison bite sting allerg cough rash heart breath pregnan birth first-aid aid cpr
	treat cure antibiot health hospital doctor nurse diabet asthma bandage splint stitch suture`)

// subjectWords are the words a question is matched against: its search words plus the words of
// the question itself.
func subjectWords(terms []string, question string) []string {
	words := append([]string(nil), terms...)
	return append(words, cleanTerms(question, 40)...)
}

func matchesAny(words, stems []string) bool {
	for _, w := range words {
		for _, s := range stems {
			if strings.HasPrefix(w, s) {
				return true
			}
		}
	}
	return false
}

// focusBooks picks the focused books whose subject matches the question, at most max of them,
// best match (most matching words) first.
func focusBooks(books []book, words []string, max int) map[string]bool {
	type pick struct {
		name  string
		score int
	}
	var picks []pick
	for _, b := range books {
		n := strings.ToLower(b.Name + " " + b.Title)
		for _, t := range topics {
			if !strings.Contains(n, t.book) {
				continue
			}
			score := 0
			for _, w := range words {
				for _, s := range t.stems {
					if strings.HasPrefix(w, s) {
						score++
						break
					}
				}
			}
			if score > 0 {
				picks = append(picks, pick{b.Name, score})
			}
			break
		}
	}
	// Stable: books arrive in priority order, so among equals the smaller book wins.
	for i := 1; i < len(picks); i++ {
		for j := i; j > 0 && picks[j].score > picks[j-1].score; j-- {
			picks[j], picks[j-1] = picks[j-1], picks[j]
		}
	}
	out := map[string]bool{}
	for i := 0; i < len(picks) && i < max; i++ {
		out[picks[i].name] = true
	}
	return out
}

func isMedical(b book) bool {
	n := strings.ToLower(b.Name + " " + b.Title)
	return strings.Contains(n, "wikimed") || strings.Contains(n, "medicine")
}
