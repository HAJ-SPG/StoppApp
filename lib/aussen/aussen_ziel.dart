/// Ziel, wenn ein Tipp im Widget die App öffnet (`stoppapp://kette-waehlen`
/// bzw. `stoppapp://einschieben`).
enum AussenZiel { ketteWaehlen, einschieben }

AussenZiel? aussenZiel(Uri? uri) => switch (uri?.host) {
      'kette-waehlen' => AussenZiel.ketteWaehlen,
      'einschieben' => AussenZiel.einschieben,
      _ => null,
    };
