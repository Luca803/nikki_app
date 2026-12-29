import '../organizer/tags.dart';

// Theme tagging constants, calibrated offline on the invented spike corpus
// (docs/superpowers/spike-embeddings: 60 notes, emb_eg2q4.json from
// EmbeddingGemma 2 q4). Vectors: first 256 dims of the 768-d output, rounded
// to 5 decimals, L2-normalised. Truth: only these 8 themes; a note whose
// themes are all outside them counts as having no theme.
//
// Chosen setup: each note (each chunk at runtime) is embedded ONCE with the
// document prompt `title: none | text: <text>`; labels are embedded with the
// search-query prompt `task: search result | query: <themeLabelPrompts[t]>`
// (spike keys `doc:` and `lab:desc:query:`). 5-fold CV theme F1 (micro):
//   doc + label/query  0.686   <- chosen (leave-one-out 0.703)
//   doc + label/class. 0.587
//   class. + label/class. 0.602, class. + label/query 0.672
// so runtime needs no second, classification-prompt embedding per chunk.
//
// Method: score = cosine(note, label) - themeMeans[label], where the mean is
// that label's mean cosine over the 60 notes. Candidates = the top-1 label
// plus any label within [themeWithinTop] of it (at most 3); a candidate is
// kept only if its score >= themeThresholds[label]. Each threshold maximises
// that label's F1 over the candidate scores, then is moved halfway to the next
// lower candidate score for margin; -1 means "always keep when a candidate".
// The cross-validated F1 above refits means and thresholds on the training
// folds only. Per-theme 5-fold P/R: lavoro 0.82/0.69, salute 0.71/0.50,
// famiglia 0.64/0.70, crescita_personale 0.78/0.88, sonno 1.00/1.00,
// amicizia 0.54/0.88, amore 0.80/0.67, stress 0.38/0.38. The shipped
// constants below are fitted on all 60 notes (in-sample F1 0.797).

/// Prompt prefix the runtime must put before [themeLabelPrompts] when it
/// embeds the label vectors (the EmbeddingGemma search-query prompt).
const themeLabelPromptPrefix = 'task: search result | query: ';

/// Model input for [theme]'s label vector.
String themeLabelInput(ThemeTag theme) =>
    '$themeLabelPromptPrefix${themeLabelPrompts[theme]}';

/// Descriptive Italian label prompts, verbatim from the spike's labels.py.
const Map<ThemeTag, String> themeLabelPrompts = {
  ThemeTag.lavoro:
      'lavoro: ufficio, colleghi, capo, carriera, progetti di lavoro',
  ThemeTag.salute:
      'salute: corpo, malattia, medico, esercizio fisico, benessere',
  ThemeTag.famiglia: 'famiglia: genitori, figli, fratelli, nonni, parenti',
  ThemeTag.crescitaPersonale:
      'crescita personale: capire me stesso, imparare, cambiare e migliorare '
      'come persona',
  ThemeTag.sonno:
      'sonno: dormire, insonnia, notti in bianco, sogni e incubi, riposo',
  ThemeTag.amicizia:
      'amicizia: amici, uscire con gli amici, rapporti di amicizia',
  ThemeTag.amore:
      "amore: partner, fidanzato, coppia, innamoramento, storie d'amore",
  ThemeTag.stress: 'stress: pressione, troppe cose da fare, scadenze, tensione, sovraccarico',
};

/// Per-label mean cosine over the spike corpus, subtracted before comparing.
const Map<ThemeTag, double> themeMeans = {
  ThemeTag.lavoro: 0.66618,
  ThemeTag.salute: 0.68423,
  ThemeTag.famiglia: 0.65804,
  ThemeTag.crescitaPersonale: 0.62735,
  ThemeTag.sonno: 0.66825,
  ThemeTag.amicizia: 0.67438,
  ThemeTag.amore: 0.66843,
  ThemeTag.stress: 0.66686,
};

/// Minimum centered score per label.
const Map<ThemeTag, double> themeThresholds = {
  ThemeTag.lavoro: 0.04315,
  ThemeTag.salute: -1.0,
  ThemeTag.famiglia: 0.02809,
  ThemeTag.crescitaPersonale: -1.0,
  ThemeTag.sonno: 0.07165,
  ThemeTag.amicizia: 0.01275,
  ThemeTag.amore: 0.02590,
  ThemeTag.stress: 0.03538,
};

/// Labels within this centered-score distance of the top label are candidates.
const themeWithinTop = 0.02;

/// Most auto tags per note.
const maxAutoTags = 3;

/// Notes with fewer words get no auto tags.
const minWordsForAutoTags = 5;
