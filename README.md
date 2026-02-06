# SmarterKeyboard

O tastatură iOS personalizată pentru limba română, cu autocorecție și predicții bazate pe inteligență artificială.

## Funcționalități

### Motor AI (on-device, fără internet)
- **Model de limbă N-Gram** — unigrame, bigrame și trigrame din corpus românesc
- **Autocorecție avansată** — model de erori bazat pe distanța de editare Damerau-Levenshtein, proximitate QWERTY, potrivire fonetică și baza de date de greșeli comune
- **Corecție automată diacritice** — transformă automat "multumesc" -> "mulțumesc", "stiinta" -> "știință", etc.
- **Predicții contextuale** — detectare domeniu (email, mesagerie, cod, URL) cu vocabular adaptat
- **Învățare adaptivă** — modelul învață din ceea ce scrii, cu boost de recency (cuvintele recente sunt preferate)
- **Persistență** — frecvențele utilizatorului sunt salvate între sesiuni via App Group

### Tastatură
- Layout QWERTY românesc cu taste dedicate pentru diacritice (ă, â, î, ș, ț)
- Bara de sugestii cu 3 predicții (prima = autocorrect candidate)
- Long-press pe taste pentru variante diacritice
- Dublu-spațiu → punct + majusculă automată
- Backspace continuu cu accelerare (după 10 caractere, șterge cuvinte întregi)
- Suport light/dark mode
- Feedback haptic
- Mod numere și simboluri

### Aplicația principală
- Wizard de onboarding pas cu pas
- Setări sincronizate cu extensia via App Group
- Opțiuni: autocorecție, predicții, haptic, învățare, ștergere date

## Arhitectură

```
SmarterKeyboard/
├── SmarterKeyboard/              # Aplicația principală (SwiftUI)
│   ├── App/
│   │   └── SmarterKeyboardApp.swift
│   ├── Views/
│   │   └── ContentView.swift     # Onboarding + Settings
│   └── Resources/
│       ├── Assets.xcassets
│       └── Info.plist
├── SmarterKeyboardExtension/     # Extensia de tastatură (UIKit)
│   ├── KeyboardViewController.swift  # Controller principal
│   ├── AI/
│   │   ├── LanguageModel.swift       # Model N-gram cu 7 straturi
│   │   ├── AutocorrectEngine.swift   # Motor de corecție multi-model
│   │   ├── PredictionEngine.swift    # Orchestrator predicții
│   │   └── RomanianCorpus.swift      # Corpus românesc (600+ cuvinte)
│   ├── UI/
│   │   ├── KeyboardView.swift        # Grid-ul de taste
│   │   ├── KeyboardButton.swift      # Buton individual
│   │   ├── KeyboardLayout.swift      # Layout-uri (litere/numere/simboluri)
│   │   └── SuggestionBar.swift       # Bara de sugestii
│   └── Info.plist
└── Shared/
    └── SharedDefaults.swift          # App Group UserDefaults
```

## Instalare

1. Deschide `SmarterKeyboard.xcodeproj` în Xcode 15+
2. Selectează o echipă de semnare (Signing Team) pentru ambele target-uri
3. Configurează App Group-ul `group.com.smarterkeyboard.shared` în portalul Apple Developer
4. Build & Run pe un dispozitiv fizic (tastatura nu funcționează în simulator)
5. Urmează pașii din onboarding: Setări → General → Tastatură → Adaugă SmarterKeyboard

## Cerințe

- iOS 16.0+
- Xcode 15.0+
- Swift 5.9+
