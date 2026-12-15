import Foundation

enum TravelLanguage: String, CaseIterable, Identifiable {
    case english = "EN"
    case spanish = "ES"

    var id: String { rawValue }

    var pairName: String { "Deutsch ↔ \(title)" }
    var shortPair: String { "DE ↔ \(rawValue)" }

    var title: String {
        switch self {
        case .english: "Englisch"
        case .spanish: "Spanisch"
        }
    }
}

enum TravelTopic: String, CaseIterable, Identifiable {
    case restaurant, train, hotel, orientation

    var id: String { rawValue }

    var title: String {
        switch self {
        case .restaurant: "Restaurant"
        case .train: "Bahn"
        case .hotel: "Hotel"
        case .orientation: "Orientierung"
        }
    }

    var icon: String {
        switch self {
        case .restaurant: "fork.knife"
        case .train: "tram.fill"
        case .hotel: "bed.double.fill"
        case .orientation: "map.fill"
        }
    }
}

struct TravelLine: Identifiable, Equatable {
    let id: String
    let topic: TravelTopic
    let german: String
    let english: String
    let spanish: String

    func text(in language: TravelLanguage) -> String {
        switch language {
        case .english: english
        case .spanish: spanish
        }
    }

    static let all: [TravelLine] = [
        .init(
            id: "restaurant.sparkling", topic: .restaurant,
            german: "Eine Flasche Sprudelwasser, bitte.",
            english: "A bottle of sparkling water, please.",
            spanish: "Una botella de agua con gas, por favor."
        ),
        .init(
            id: "restaurant.recommendation", topic: .restaurant,
            german: "Was können Sie empfehlen?",
            english: "What would you recommend?",
            spanish: "¿Qué me recomienda?"
        ),
        .init(
            id: "restaurant.special", topic: .restaurant,
            german: "Heute kann ich den Fisch empfehlen.",
            english: "I'd recommend the fish today.",
            spanish: "Hoy le recomiendo el pescado."
        ),
        .init(
            id: "restaurant.vegetarian", topic: .restaurant,
            german: "Haben Sie auch etwas Vegetarisches?",
            english: "Do you have any vegetarian options?",
            spanish: "¿Tienen alguna opción vegetariana?"
        ),
        .init(
            id: "restaurant.bill", topic: .restaurant,
            german: "Könnten wir bitte die Rechnung bekommen?",
            english: "Could we have the bill, please?",
            spanish: "¿Nos trae la cuenta, por favor?"
        ),
        .init(
            id: "restaurant.split", topic: .restaurant,
            german: "Zahlen Sie zusammen oder getrennt?",
            english: "Are you paying together or separately?",
            spanish: "¿Van a pagar juntos o por separado?"
        ),
        .init(
            id: "restaurant.together", topic: .restaurant,
            german: "Zusammen, bitte.",
            english: "Together, please.",
            spanish: "Todo junto, por favor."
        ),

        .init(
            id: "train.london", topic: .train,
            german: "Fährt dieser Zug nach London?",
            english: "Does this train go to London?",
            spanish: "¿Este tren va a Londres?"
        ),
        .init(
            id: "train.reading", topic: .train,
            german: "Ja, aber steigen Sie in Reading um.",
            english: "Yes, but you'll need to change at Reading.",
            spanish: "Sí, pero tiene que cambiar de tren en Reading."
        ),
        .init(
            id: "train.platform", topic: .train,
            german: "Von welchem Gleis fährt der Anschlusszug ab?",
            english: "Which platform does the connecting train leave from?",
            spanish: "¿De qué andén sale el tren de enlace?"
        ),
        .init(
            id: "train.opposite", topic: .train,
            german: "Gleis vier, gleich gegenüber.",
            english: "Platform four, just across from here.",
            spanish: "Del andén cuatro, justo enfrente."
        ),
        .init(
            id: "train.ticket", topic: .train,
            german: "Gilt meine Fahrkarte auch für den nächsten Zug?",
            english: "Can I use my ticket on the next train too?",
            spanish: "¿Me sirve este billete también para el próximo tren?"
        ),
        .init(
            id: "train.delay", topic: .train,
            german: "Wie viel Verspätung hat der Zug?",
            english: "How late is the train running?",
            spanish: "¿Cuánto retraso lleva el tren?"
        ),
        .init(
            id: "train.minutes", topic: .train,
            german: "Etwa zehn Minuten.",
            english: "About ten minutes.",
            spanish: "Unos diez minutos."
        ),

        .init(
            id: "hotel.reservation", topic: .hotel,
            german: "Ich habe ein Zimmer für zwei Nächte reserviert.",
            english: "I've booked a room for two nights.",
            spanish: "He reservado una habitación para dos noches."
        ),
        .init(
            id: "hotel.name", topic: .hotel,
            german: "Auf welchen Namen läuft die Reservierung?",
            english: "What name is the booking under?",
            spanish: "¿A nombre de quién está la reserva?"
        ),
        .init(
            id: "hotel.quiet", topic: .hotel,
            german: "Hätten Sie ein ruhiges Zimmer?",
            english: "Do you have a quiet room available?",
            spanish: "¿Tienen alguna habitación tranquila disponible?"
        ),
        .init(
            id: "hotel.breakfast", topic: .hotel,
            german: "Wann gibt es Frühstück?",
            english: "What time is breakfast?",
            spanish: "¿A qué hora se sirve el desayuno?"
        ),
        .init(
            id: "hotel.hours", topic: .hotel,
            german: "Von sieben bis zehn Uhr im Erdgeschoss.",
            english: "From seven to ten on the ground floor.",
            spanish: "De siete a diez en la planta baja."
        ),
        .init(
            id: "hotel.bags", topic: .hotel,
            german: "Kann ich mein Gepäck nach dem Auschecken hier lassen?",
            english: "Can I leave my luggage here after I check out?",
            spanish: "¿Puedo dejar aquí mi equipaje después de hacer el check-out?"
        ),
        .init(
            id: "hotel.pickup", topic: .hotel,
            german: "Gern. Wann holen Sie es ab?",
            english: "Of course. When will you pick it up?",
            spanish: "Claro. ¿Cuándo va a recogerlo?"
        ),

        .init(
            id: "orientation.station", topic: .orientation,
            german: "Entschuldigung, wie komme ich zum Bahnhof?",
            english: "Excuse me, how do I get to the train station?",
            spanish: "Disculpe, ¿cómo llego a la estación de tren?"
        ),
        .init(
            id: "orientation.straight", topic: .orientation,
            german: "Gehen Sie geradeaus bis zur Ampel.",
            english: "Go straight ahead to the traffic lights.",
            spanish: "Siga recto hasta el semáforo."
        ),
        .init(
            id: "orientation.turn", topic: .orientation,
            german: "Und dann links oder rechts?",
            english: "And then left or right?",
            spanish: "¿Y luego a la izquierda o a la derecha?"
        ),
        .init(
            id: "orientation.left", topic: .orientation,
            german: "Links, gleich hinter der Apotheke.",
            english: "Left, just past the pharmacy.",
            spanish: "A la izquierda, justo después de la farmacia."
        ),
        .init(
            id: "orientation.walk", topic: .orientation,
            german: "Wie lange dauert es zu Fuß?",
            english: "How long does it take to walk there?",
            spanish: "¿Cuánto se tarda a pie?"
        ),
        .init(
            id: "orientation.minutes", topic: .orientation,
            german: "In fünf Minuten sind Sie da.",
            english: "You'll be there in five minutes.",
            spanish: "En cinco minutos llega."
        ),
        .init(
            id: "orientation.map", topic: .orientation,
            german: "Können Sie mir das auf der Karte zeigen?",
            english: "Could you show me on the map?",
            spanish: "¿Me lo puede señalar en el mapa?"
        )
    ]
}

/// Both roles share one translation. A clip, when available, belongs to the target text.
struct TravelTurn {
    let guest: Bool
    let outgoing: Phrase
    let incoming: Phrase

    func phrase(fromGerman: Bool) -> Phrase {
        fromGerman ? outgoing : incoming
    }
}

extension TravelLanguage {
    var restaurantDialogue: [TravelTurn] {
        let prefix = rawValue.lowercased()
        func turn(_ id: String, guest: Bool, german: String, foreign: String, germanClip: Int, foreignClip: Int) -> TravelTurn {
            TravelTurn(
                guest: guest,
                outgoing: Phrase(source: german, translated: foreign, direction: "DE → \(rawValue)",
                                 clip: prefix + String(foreignClip), entryID: id),
                incoming: Phrase(source: foreign, translated: german, direction: "\(rawValue) → DE",
                                 clip: prefix + String(germanClip), entryID: id)
            )
        }
        return [
            turn("restaurant.order", guest: true, german: "Für mich bitte eine Paella und ein Glas Wasser.",
                 foreign: self == .spanish ? "Quisiera una paella y un vaso de agua, por favor." : "I’d like the paella and a glass of water, please.",
                 germanClip: 0, foreignClip: 1),
            turn("restaurant.water", guest: false, german: self == .spanish ? "Möchten Sie das Wasser mit oder ohne Kohlensäure?" : "Möchten Sie stilles Wasser oder Sprudelwasser?",
                 foreign: self == .spanish ? "¿Quiere el agua con gas o sin gas?" : "Would you like your water still or sparkling?",
                 germanClip: 3, foreignClip: 2),
            turn("restaurant.still", guest: true, german: "Ohne Kohlensäure, bitte. Danke.",
                 foreign: self == .spanish ? "Sin gas, por favor. Gracias." : "Still, please. Thank you.",
                 germanClip: 4, foreignClip: 5)
        ]
    }

    func phrases(for topic: TravelTopic, fromGerman: Bool, replyingTo previous: String? = nil) -> [Phrase] {
        var result = topic == .restaurant ? restaurantDialogue.map { $0.phrase(fromGerman: fromGerman) } : []
        for line in TravelLine.all where line.topic == topic {
            let other = line.text(in: self)
            result.append(Phrase(
                source: fromGerman ? line.german : other,
                translated: fromGerman ? other : line.german,
                direction: fromGerman ? "DE → \(rawValue)" : "\(rawValue) → DE",
                clip: nil, entryID: line.id
            ))
        }
        guard let previous, let replies = Self.replies[previous] else { return result }
        let suggested = replies.compactMap { id in result.first { $0.entryID == id } }
        return suggested + result.filter { !replies.contains($0.entryID ?? "") }
    }

    // Surface likely follow-ups first without choosing an answer on the other person's behalf.
    private static let replies: [String: [String]] = [
        "restaurant.order": ["restaurant.water"],
        "restaurant.water": ["restaurant.still", "restaurant.sparkling"],
        "restaurant.recommendation": ["restaurant.special"],
        "restaurant.bill": ["restaurant.split"],
        "restaurant.split": ["restaurant.together"],
        "train.london": ["train.reading"],
        "train.reading": ["train.platform"],
        "train.platform": ["train.opposite"],
        "train.delay": ["train.minutes"],
        "hotel.reservation": ["hotel.name"],
        "hotel.breakfast": ["hotel.hours"],
        "hotel.bags": ["hotel.pickup"],
        "orientation.station": ["orientation.straight"],
        "orientation.straight": ["orientation.turn"],
        "orientation.turn": ["orientation.left"],
        "orientation.left": ["orientation.walk"],
        "orientation.walk": ["orientation.minutes"]
    ]
}
