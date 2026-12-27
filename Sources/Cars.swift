import SwiftUI

/// The body types Plugd can draw. Every drawing faces right in a 370 × 150 box and stands on its bottom edge.
/// The website reads the same paths from this file (tools/site.py).
enum CarShape: String, CaseIterable, Codable, Identifiable {
    case sedan, hatchback, suv, pickup, coupe, mpv, van
    var id: Self { self }

    var title: String {
        switch self {
        case .sedan: "Sedan"
        case .hatchback: "Hatchback"
        case .suv: "SUV"
        case .pickup: "Pickup"
        case .coupe: "Coupe"
        case .mpv: "Minivan"
        case .van: "Van"
        }
    }

    var art: CarArt {
        switch self {
        case .sedan: Self.sedanArt
        case .hatchback: Self.hatchbackArt
        case .suv: Self.suvArt
        case .pickup: Self.pickupArt
        case .coupe: Self.coupeArt
        case .mpv: Self.mpvArt
        case .van: Self.vanArt
        }
    }

    static let sedanArt = CarArt(
        body: "M15 126 C10 116 9 104 11 92 C12 83 15 77 22 75 L28 74 L58 71 C84 53 110 42 146 40 C188 39 214 50 251 73 C290 75 326 81 346 92 C357 98 361 108 360 120 C360 128 356 132 348 132 L26 132 C20 132 17 131 15 126 Z",
        glass: "M70 72 C76 67 82 63 89 60 L95 73 L71 73 Z M94 57 C110 50 126 47 146 47 L156 47 L158 74 L101 73 Z M163 47 C194 47 211 56 235 74 L165 74 Z",
        lines: "M162 78 L161 123 M238 80 C239 97 234 112 226 122 M98 77 C100 84 104 88 109 94 M137 87 L149 87 M208 88 L220 88",
        head: "M320 85 C338 87 350 94 357 104 L337 100 C330 97 324 92 320 85 Z",
        tail: "M9 80 L46 77 C42 85 36 90 27 91 L9 93 Z",
        trim: "M88 60 L94 57 L101 74 L95 74 Z M156 47 L163 47 L165 75 L158 75 Z M226 75 L238 75 Q243 76 242 81 L230 82 Q225 80 226 75 Z M108 126 L254 126 L254 132 L108 132 Z M334 121 L360 117 L360 120 C360 128 356 132 348 132 L322 132 Z M13 121 L38 122 L46 132 L26 132 C20 132 17 131 15 126 Z M316 84 C336 84 352 92 360 107 L336 103 C327 99 320 92 316 84 Z",
        shine: "M122 49 L140 47 L118 73 L101 73 Z M184 49 L195 51 L180 74 L168 74 Z M112 98 C150 93 200 92 250 95 L250 97 C200 94 150 95 112 100 Z",
        wheels: [77, 287], radius: 29, sill: 132)
    static let hatchbackArt = CarArt(
        body: "M44 125 C40 117 38 107 40 97 C41 88 44 82 48 76 L60 52 L55 45 C68 40 84 39 100 38 C150 35 200 37 230 52 L262 74 C300 76 330 83 344 94 C353 101 356 110 355 121 C355 129 351 132 344 132 L54 132 C48 132 46 130 44 125 Z",
        glass: "M79 72 L90 55 Q94 48 102 47 L107 73 Z M113 46 L148 45 L150 74 L114 73 Z M156 45 C190 45 210 50 224 58 L247 75 L158 74 Z",
        lines: "M154 78 L153 123 M250 81 C251 98 246 112 238 122 M106 77 C108 83 114 88 122 95 M130 87 L142 87 M212 87 L224 87",
        head: "M316 87 C333 89 345 96 352 107 L330 102 C323 98 319 93 316 87 Z",
        tail: "M44 73 L65 70 C68 80 65 89 57 95 L36 99 Q38 86 44 73 Z",
        trim: "M102 46 L113 45 L114 74 L107 74 Z M148 44 L156 44 L158 75 L150 75 Z M238 76 L250 76 Q255 77 254 82 L242 83 Q237 81 238 76 Z M124 126 L250 126 L250 132 L124 132 Z M330 121 L355 117 L355 121 C355 129 351 132 344 132 L318 132 Z M42 120 L58 122 L64 132 L54 132 C48 132 46 130 44 125 Z M312 86 C332 85 349 94 355 111 L328 105 C320 101 315 94 312 86 Z M49 74 L66 68.5 C70 80 67 91 58 96.5 L40 100 L40 97 C41 88 44 82 49 74 Z M55 45 L88 39 L62 48 L61 52 Z",
        shine: "M122 46 L138 45 L120 73 L114 73 L114 59 Z M178 46 L190 47 L176 74 L164 74 Z M126 98 C160 93 205 92 248 95 L248 97 C205 94 160 95 126 100 Z",
        wheels: [92, 284], radius: 30, sill: 132)
    static let suvArt = CarArt(
        body: "M13 114 C10 102 9 90 10 78 C11 69 14 64 18 57 L32 31 C36 23 44 20 56 19 L188 18 C208 18 219 22 230 32 L262 62 L326 67 C346 69 354 76 357 88 L361 106 C362 117 358 122 348 122 L24 122 C17 122 14 120 13 114 Z",
        glass: "M42 58 L54 35 Q58 29 68 29 L100 29 L100 59 Z M107 29 L162 29 L163 60 L107 59 Z M169 29 L190 29 Q206 29 216 38 L240 61 L170 60 Z",
        lines: "M166 64 L166 109 M103 63 L103 80 M246 68 C250 84 246 98 240 107 M146 74 L158 74 M212 75 L224 75",
        head: "M330 71 L350 72 Q357 80 361 92 L341 91 Q333 83 330 71 Z",
        tail: "M14 57 L27 57 L25 90 L7 93 L8 76 Q9 66 14 57 Z",
        trim: "M54 12 L188 11 Q198 11 201 20 L192 19 Q190 16 184 16 L72 17 Q64 17 62 20 L46 21 Q46 13 54 12 Z M100 29 L107 29 L107 60 L100 60 Z M162 29 L169 29 L170 61 L163 61 Z M232 62 L245 62 Q251 63 250 70 L236 71 Q231 68 232 62 Z M116 111 L256 111 L256 122 L116 122 Z M332 109 L361 105 L361 106 C362 117 358 122 348 122 L326 122 Z M12 108 L38 109 L46 122 L24 122 C17 122 14 120 13 114 Z M326 67 C346 69 354 76 357 88 L359 95 L338 94 Q328 86 326 67 Z",
        shine: "M126 29 L146 29 L122 59 L108 59 L108 51 Z M184 29 L197 29 L180 60 L171 60 L171 47 Z M122 82 L250 82 L250 84 L122 84 Z",
        wheels: [82, 290], radius: 33, sill: 122)
    static let pickupArt = CarArt(
        body: "M11 106 L8 68 C8 61 10 58 16 58 L142 57 L151 24 C154 13 160 9 172 9 L218 9 C234 9 243 13 252 24 L278 55 L330 59 C350 61 358 67 360 80 L363 102 C364 111 360 114 352 114 L20 114 C14 114 12 112 11 106 Z",
        glass: "M165 19 L194 19 L195 52 L156 52 Z M202 19 L218 19 Q232 19 240 28 L261 53 L203 52 Z",
        lines: "M146 63 L146 102 M199 57 L199 102 M265 64 C268 78 265 90 259 98 M176 67 L188 67 M236 68 L248 68 M24 70 L138 69",
        head: "M334 63 L352 65 Q359 71 362 84 L345 82 Q337 74 334 63 Z",
        tail: "M5 64 L16 64 L17 88 L6 88 Z",
        trim: "M16 54 L139 53 L142 57 L142 60 L9 61 Q9 55 16 54 Z M194 18 L202 18 L203 53 L195 53 Z M252 54 L265 54 Q271 55 270 62 L256 63 Q251 61 252 54 Z M112 105 L260 105 L260 114 L112 114 Z M336 100 L363 97 L363 102 C364 111 360 114 352 114 L330 114 Z M4 101 L34 102 L42 114 L16 114 Q6 113 4 101 Z M330 59 C350 61 358 67 360 80 L361 87 L342 85 Q332 77 330 59 Z",
        shine: "M178 19 L190 19 L172 52 L160 52 Z M216 19 L226 21 L212 52 L204 52 L204 44 Z M118 79 L254 79 L254 81 L118 81 Z",
        wheels: [77, 294], radius: 34, sill: 114)
    static let coupeArt = CarArt(
        body: "M14 124 C10 114 8 104 9 96 C9 88 9 82 11 77 C26 78 40 77 54 74 C86 58 116 51 146 51 C178 51 200 60 224 78 C278 80 326 84 346 93 C358 99 363 108 361 119 C360 128 356 132 348 132 L26 132 C19 132 16 130 14 124 Z",
        glass: "M76 76 C92 66 108 61 122 59 L130 78 Z M130 58 C158 53 184 61 206 79 L138 78 Z",
        lines: "M130 82 C127 98 129 112 135 122 M214 86 C218 100 215 113 207 122 M140 91 L152 91",
        head: "M321 87 C338 88 350 94 358 104 L338 100 C330 97 325 93 321 87 Z",
        tail: "M5 85 L44 83 L38 93 L5 96 Z",
        trim: "M121 59 L130 57 L138 79 L130 79 Z M198 79 L210 79 Q215 80 214 85 L202 86 Q197 84 198 79 Z M112 126 L258 126 L258 132 L112 132 Z M332 119 L361 114 L361 119 C360 128 356 132 348 132 L322 132 Z M12 119 L38 120 L46 132 L26 132 C19 132 16 130 14 124 Z M317 85 C338 85 354 94 361 108 L337 103 C327 99 321 93 317 85 Z M10 82 L48 80 L41 95.5 L9 98.5 Z",
        shine: "M152 56 L166 58 L152 78 L141 78 L138 71 Z M114 104 C150 110 210 104 256 98 L256 100 C210 106 150 112 114 106 Z",
        wheels: [79, 291], radius: 31, sill: 132)
    static let mpvArt = CarArt(
        body: "M15 122 C11 110 10 98 11 86 C12 76 15 69 19 61 L33 34 C37 27 46 25 60 24 L160 22 C200 22 222 31 248 50 L282 74 C318 77 342 85 351 97 C358 106 360 114 359 122 C358 128 354 130 348 130 L26 130 C19 130 16 128 15 122 Z",
        glass: "M42 64 L55 40 Q59 34 70 34 L94 33 L95 66 Z M101 33 L154 32 L156 68 L102 66 Z M161 32 C188 32 204 37 220 46 L222 71 L163 68 Z M227 50 L258 73 L228 71 Z",
        lines: "M159 72 L159 121 M98 70 L98 84 M264 82 C266 96 262 108 254 118 M40 76 L152 75 M138 84 L150 84 M212 85 L224 85",
        head: "M318 85 C337 87 349 95 357 107 L334 102 C326 98 321 92 318 85 Z",
        tail: "M17 58 L31 59 C31 72 29 82 25 92 L7 95 L8 82 Q10 70 17 58 Z",
        trim: "M94 33 L101 33 L102 67 L95 67 Z M154 31 L161 31 L163 69 L156 69 Z M220 46 L227 50 L228 72 L222 72 Z M250 75 L262 75 Q267 76 266 82 L254 83 Q249 81 250 75 Z M116 123 L256 123 L256 130 L116 130 Z M332 119 L359 115 L359 122 C358 128 354 130 348 130 L322 130 Z M14 118 L42 119 L50 130 L26 130 C19 130 16 128 15 122 Z M314 84 C336 83 352 94 358 111 L332 106 C322 101 317 93 314 84 Z",
        shine: "M120 33 L138 32 L114 66 L103 66 L103 57 Z M180 33 L192 34 L175 68 L164 68 L163 59 Z M118 96 C160 92 210 91 254 93 L254 95 C210 93 160 94 118 98 Z",
        wheels: [84, 290], radius: 30, sill: 130)
    static let vanArt = CarArt(
        body: "M11 116 L9 18 C9 9 13 6 22 6 L212 5 C232 5 242 9 252 20 L286 62 L334 71 C352 75 358 82 360 95 L363 112 C363 121 359 124 350 124 L22 124 C15 124 12 122 11 116 Z",
        glass: "M206 20 L226 20 Q236 20 243 28 L270 63 L206 63 Z",
        lines: "M200 14 L200 111 M116 14 L116 111 M122 74 L196 74 M272 78 C272 90 268 100 262 108 M182 82 L194 82 M210 73 L222 73 M22 88 L112 88",
        head: "M322 71 L344 76 Q353 82 359 99 L341 97 Q328 87 322 71 Z",
        tail: "M6 46 L18 46 L18 86 L7 86 Z",
        trim: "M260 52 L270 52 Q276 53 276 60 L276 72 Q275 77 268 77 L263 77 Q258 75 258 68 Z M104 113 L262 113 L262 124 L104 124 Z M326 107 L363 103 L363 112 C363 121 359 124 350 124 L320 124 Z M9 105 L34 106 L42 124 L22 124 C15 124 12 122 11 116 Z M317 68 L334 71 C352 75 358 82 360 95 L361 103 L338 101 Q322 90 317 68 Z",
        shine: "M220 20 L232 21 L212 62 L207 62 L207 48 Z M22 30 L194 29 L194 31 L22 32 Z",
        wheels: [71, 295], radius: 31, sill: 124)
    /// A car under its dust cover: Plugd does not know yet which one it is.
    static let cover = CarArt(
        body: "M6 142 C10 124 8 106 14 92 C18 82 28 79 44 77 C62 76 74 70 92 58 C108 47 124 42 150 41 C184 40 204 46 220 57 C234 68 246 73 268 75 C304 77 332 81 346 91 C358 101 360 122 366 142 C354 143 342 137 326 137 C308 137 300 142 284 142 C268 142 258 136 240 136 C222 136 212 142 194 142 C176 142 166 136 148 136 C130 136 120 142 102 142 C84 142 74 137 56 137 C38 137 24 144 6 142 Z",
        glass: "",
        lines: "M94 59 C84 82 72 108 56 134 M96 64 C104 90 104 114 102 138 M152 45 C144 72 140 104 146 131 M212 54 C208 82 202 112 194 138 M222 61 C232 82 238 106 240 132 M224 62 C250 82 272 108 284 138 M330 86 C332 102 330 118 326 133 M24 86 C18 102 20 118 16 136 M40 80 C46 96 42 116 36 134 M176 46 C182 72 178 104 170 134",
        head: "",
        tail: "",
        trim: "",
        shine: "M96 60 C112 49 130 45 150 44 C182 43 200 48 214 57 C198 52 180 50 150 51 C128 52 112 55 96 60 Z M266 78 C304 80 330 84 343 93 C326 87 304 84 276 84 Z M20 88 C24 82 34 80 48 79 C66 78 76 74 88 66 C78 76 66 82 48 83 C36 84 28 85 20 88 Z",
        wheels: [78, 288], radius: 28, sill: 112)

    /// Model words in FORScan's name for the car → its body. The first match wins, so longer names come first.
    static let models: [(String, CarShape)] = [
        ("transit connect", .mpv), ("tourneo", .mpv), ("grand c-max", .mpv), ("c-max", .mpv), ("b-max", .mpv), ("s-max", .mpv), ("galaxy", .mpv),
        ("windstar", .mpv), ("freestar", .mpv), ("monterey", .mpv), ("mazda 5", .mpv), ("mazda5", .mpv), ("mpv", .mpv), ("premacy", .mpv),
        ("mustang mach", .suv), ("mach-e", .suv), ("mustang", .coupe), ("mx-5", .coupe), ("miata", .coupe), ("rx-8", .coupe), ("probe", .coupe), ("cougar", .coupe), ("thunderbird", .coupe), ("ford gt", .coupe), ("puma", .suv),
        ("sport trac", .pickup), ("f-150", .pickup), ("f150", .pickup), ("f-250", .pickup), ("f-350", .pickup), ("f-450", .pickup), ("f-550", .pickup), ("f-series", .pickup), ("super duty", .pickup),
        ("raptor", .pickup), ("lightning", .pickup), ("ranger", .pickup), ("maverick", .pickup), ("bt-50", .pickup), ("mark lt", .pickup), ("b-series", .pickup),
        ("transit", .van), ("e-150", .van), ("e-250", .van), ("e-350", .van), ("e-450", .van), ("e-series", .van), ("econoline", .van),
        ("explorer", .suv), ("expedition", .suv), ("escape", .suv), ("edge", .suv), ("bronco", .suv), ("kuga", .suv), ("ecosport", .suv), ("everest", .suv), ("territory", .suv), ("endeavour", .suv), ("excursion", .suv), ("flex", .suv), ("freestyle", .suv), ("taurus x", .suv),
        ("navigator", .suv), ("aviator", .suv), ("nautilus", .suv), ("corsair", .suv), ("mkc", .suv), ("mkx", .suv), ("mkt", .suv), ("mountaineer", .suv), ("mariner", .suv), ("cx-", .suv), ("tribute", .suv),
        ("ka", .hatchback), ("ka+", .hatchback), ("fiesta", .hatchback), ("focus", .hatchback), ("fusion", .sedan), ("figo", .hatchback), ("mazda 2", .hatchback), ("mazda2", .hatchback), ("mazda 3", .hatchback), ("mazda3", .hatchback), ("demio", .hatchback), ("axela", .hatchback),
        ("taurus", .sedan), ("mondeo", .sedan), ("five hundred", .sedan), ("crown victoria", .sedan), ("contour", .sedan), ("escort", .sedan), ("falcon", .sedan), ("sable", .sedan), ("milan", .sedan), ("marquis", .sedan), ("montego", .sedan),
        ("continental", .sedan), ("town car", .sedan), ("zephyr", .sedan), ("mkz", .sedan), ("mks", .sedan), ("lincoln ls", .sedan), ("mazda 6", .sedan), ("mazda6", .sedan), ("atenza", .sedan),
    ]

    /// nil when the name is not in the list: the car then stays under its cover until its owner picks a shape.
    static func of(_ name: String) -> CarShape? {
        let n = " " + name.lowercased() + " "
        return models.first { n.contains(" " + $0.0 + ($0.0.count < 3 ? " " : "")) }?.1
    }
}

/// One drawing. The paths are read from their text once, when the drawing is first used.
struct CarArt: Equatable {
    /// `trim` is the black plastic, `shine` the light on paint and glass.
    let body, glass, lines, head, tail, trim, shine: Path
    let wheels: [CGFloat]
    let radius, sill: CGFloat

    init(body: String, glass: String, lines: String, head: String, tail: String, trim: String, shine: String, wheels: [CGFloat], radius: CGFloat, sill: CGFloat) {
        (self.body, self.glass, self.lines, self.head, self.tail) = (Self.path(body), Self.path(glass), Self.path(lines), Self.path(head), Self.path(tail))
        (self.trim, self.shine) = (Self.path(trim), Self.path(shine))
        (self.wheels, self.radius, self.sill) = (wheels, radius, sill)
    }

    /// The dark arch above each wheel, cut off at the bottom of the body.
    var arches: Path {
        var p = Path()
        for x in wheels {
            let r = radius + 6, up = 150 - radius - sill
            let half = Double(acos(max(-1, min(1, -up / r))))
            p.move(to: CGPoint(x: x, y: sill))
            p.addArc(center: CGPoint(x: x, y: 150 - radius), radius: r, startAngle: .radians(-.pi / 2 - half), endAngle: .radians(-.pi / 2 + half), clockwise: false)
            p.closeSubpath()
        }
        return p
    }

    /// Reads the SVG letters M, L, C, Q and Z, the only ones used here.
    static func path(_ text: String) -> Path {
        var p = Path(), letter = "", n: [CGFloat] = []
        func flush() {
            let pts = stride(from: 0, to: n.count - 1, by: 2).map { CGPoint(x: n[$0], y: n[$0 + 1]) }
            switch letter {
            case "M": if let a = pts.first { p.move(to: a) }
            case "L": pts.forEach { p.addLine(to: $0) }
            case "Q": for i in stride(from: 0, to: pts.count - 1, by: 2) { p.addQuadCurve(to: pts[i + 1], control: pts[i]) }
            case "C": for i in stride(from: 0, to: pts.count - 2, by: 3) { p.addCurve(to: pts[i + 2], control1: pts[i], control2: pts[i + 1]) }
            case "Z": p.closeSubpath()
            default: break
            }
            n = []
        }
        for part in text.split(separator: " ") {
            var rest = part
            if let c = rest.first, c.isLetter { flush(); letter = String(c); rest = rest.dropFirst() }
            if let v = Double(rest) { n.append(v) }
        }
        flush()
        return p
    }
}

enum Paint: String, CaseIterable, Codable, Identifiable {
    case blue, white, silver, gray, black, red, orange, green
    var id: Self { self }

    var color: Color {
        let h: UInt32 = switch self {
        case .blue: 0x2F5D8C
        case .white: 0xF2EFE8
        case .silver: 0xB4B8BB
        case .gray: 0x6B6F73
        case .black: 0x2B2826
        case .red: 0xA8322A
        case .orange: 0xD9772B
        case .green: 0x3F5E4A
        }
        return Color(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255)
    }

    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// A car Plugd has seen in FORScan's log, and how its owner wants it to look.
struct Car: Codable, Equatable, Identifiable {
    /// The label code history and backups use, "Ford Mondeo · VIN …23456". Empty before the first car is known.
    var id = ""
    var model = ""
    var year: String?
    /// What the owner typed or picked, instead of FORScan's name and Plugd's guess.
    var name: String?
    var picked: CarShape?
    var paint = Paint.blue

    var shape: CarShape? { picked ?? CarShape.of(model) }
    var title: String { name ?? (model.isEmpty ? L("Your car") : model) }
    var vinTail: Substring? { id.isEmpty ? nil : id.suffix(5) }
}

extension Engine {
    var car: Car { cars.first { $0.id == carID } ?? Car(id: "") }

    func edit(_ change: (inout Car) -> Void) {
        var c = car
        change(&c)
        if let i = cars.firstIndex(where: { $0.id == c.id }) { cars[i] = c } else { cars.append(c) }
        carID = c.id
    }

    /// Looks for cars in what FORScan added to its log since the last look. The newest one becomes the current car.
    func findCars() {
        guard !findingCars, let log = forscanLog() else { return }
        let size = fileSize(log)
        if size < carLogRead { carLogRead = 0 }   // a new log
        guard size > carLogRead else { return }
        findingCars = true
        let from = carLogRead
        Task {
            let (found, read) = await Task.detached { Self.newCars(in: log, from: from) }.value
            findingCars = false
            carLogRead = read
            guard !found.isEmpty else { return }
            let (all, newest) = Self.merged(cars, found)
            cars = all
            // The first look reads the whole log again: it must not undo a car the owner switched to.
            if from > 0 || !found.contains(where: { $0.id == carID }) { carID = newest }
        }
    }

    nonisolated static func newCars(in log: URL, from: UInt64) -> ([Car], UInt64) {
        guard let f = try? FileHandle(forReadingFrom: log) else { return ([], from) }
        defer { try? f.close() }
        guard (try? f.seek(toOffset: from)) != nil, let data = try? f.readToEnd(), let end = data.lastIndex(of: 10) else { return ([], from) }
        // A line FORScan is still writing waits for the next look.
        let whole = data[data.startIndex...end]
        return (logCars(String(decoding: whole, as: UTF8.self)), from + UInt64(whole.count))
    }

    /// Every car in the log, oldest first, each once at its last place.
    nonisolated static func logCars(_ log: String) -> [Car] {
        var all: [Car] = []
        for line in log.split(whereSeparator: \.isNewline) where line.contains(" Vehicle] ") {
            guard let id = carLabel(log: String(line)), let v = line.range(of: " Vehicle] "), let vin = line.range(of: ", VIN: ", options: .backwards) else { continue }
            let words = line[v.upperBound..<vin.lowerBound].split(separator: " ")
            let two = words.prefix(2).joined(separator: " ")
            let model = words.count > 2 && twoWordModels.contains(words[2].lowercased()) ? two + " " + words[2] : two
            all.removeAll { $0.id == id }
            all.append(Car(id: id, model: model, year: carInfo(log: String(line))?.year))
        }
        return all
    }
    /// The second half of names like Transit Connect, Grand C-Max and Town Car.
    private nonisolated static let twoWordModels: Set = ["connect", "custom", "c-max", "victoria", "car", "marquis", "hundred", "trac", "mach-e", "duty", "x", "gt"]

    /// Adds the found cars and keeps what the owner chose. Choices made before any car was known go to the newest one.
    nonisolated static func merged(_ old: [Car], _ found: [Car]) -> ([Car], String?) {
        var all = old
        for c in found {
            if let i = all.firstIndex(where: { $0.id == c.id }) { all[i].model = c.model; all[i].year = c.year } else { all.append(c) }
        }
        if let last = found.last, let i = all.firstIndex(where: \.id.isEmpty) {
            let draft = all.remove(at: i)
            if !old.contains(where: { $0.id == last.id }), let j = all.firstIndex(where: { $0.id == last.id }) {
                (all[j].name, all[j].picked, all[j].paint) = (draft.name, draft.picked, draft.paint)
            }
        }
        return (all, found.last?.id)
    }

    /// The car itself gave its VIN: show that car, or an unknown one when FORScan has not connected to it yet. The VIN is not kept.
    func recognize(vin: String?) {
        guard let vin, cars.contains(where: { !$0.id.isEmpty }) else { return }
        let known = Self.known(vin: vin, in: cars)?.id
        if carID != known { carID = known }
    }

    nonisolated static func known(vin: String, in cars: [Car]) -> Car? {
        cars.first { $0.vinTail.map { vin.hasSuffix($0) } ?? false }
    }

    nonisolated static func carsSelfTest() -> [String] {
        var fails: [String] = []
        let check = { (what: String, ok: Bool) in if !ok { fails.append("cars: " + what) } }
        for (name, want) in [("Ford Mondeo EVOS", CarShape.sedan), ("Ford F-150", .pickup), ("Ford Transit Connect", .mpv), ("Ford Transit", .van), ("Ford Mustang", .coupe),
                             ("Ford Mustang Mach-E", .suv), ("Ford Escape", .suv), ("Ford Focus", .hatchback), ("MAZDA CX-5", .suv), ("Ford Grand C-Max", .mpv), ("Lincoln Town Car", .sedan), ("Ford Ka", .hatchback)] {
            check(name, CarShape.of(name) == want)
        }
        check("unknown model", CarShape.of("Ford Something") == nil && CarShape.of("") == nil)
        let a = "2026 [Ford Vehicle] Ford Focus 1.0L ( 2018 MY ), VIN: 1FA*********11111\r\n"
        let b = "2026 [Ford Vehicle] Ford Transit Connect 1.5L ( 2021 MY ), VIN: 1FA*********23456\r\n"
        let demo = "2026 [Ford Vehicle] Ford Focus Zetec 1.8L 2002 MY, VIN: FOR*********\r\n"
        let got = logCars(a + b + demo + a)
        check("log", got.map(\.id) == ["Ford Transit · VIN …23456", "Ford Focus · VIN …11111"] && got.first?.model == "Ford Transit Connect" && got.last?.year == "2018")
        let draft = Car(name: "Blue one", picked: .suv, paint: .red)
        let (first, id) = merged([draft], [got[1]])
        check("draft moves to the first car", first.count == 1 && first[0].name == "Blue one" && first[0].shape == .suv && first[0].paint == .red && id == got[1].id)
        let (again, _) = merged(first, [got[1]])
        check("owner's choices stay", again == first)
        check("vin", known(vin: "1FAHP2E89DG123456", in: got)?.model == "Ford Transit Connect" && known(vin: "1FAHP2E89DG100000", in: got) == nil && known(vin: "1FAHP2E89DG100000", in: [draft]) == nil)
        for (text, want) in [("014 \r0: 49 02 01 31 46 41 \r1: 48 50 32 45 38 39 44 \r2: 47 31 32 33 34 35 36 \r\r>", "1FAHP2E89DG123456"),
                             ("49 02 01 00 00 00 31\r49 02 02 46 41 48 50\r49 02 03 32 45 38 39\r49 02 04 44 47 31 32\r49 02 05 33 34 35 36\r>", "1FAHP2E89DG123456"),
                             ("NO DATA\r>", nil), ("7F 09 12\r>", nil), ("49 02 01 31 46 41\r>", nil)] as [(String, String?)] {
            check("VIN reply \(want ?? text.debugDescription)", ELM.vin(text) == want)
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-cars-\(getpid()).log")
        defer { try? FileManager.default.removeItem(at: dir) }
        try? Data((a + b.dropLast(6)).utf8).write(to: dir)
        let (one, read) = newCars(in: dir, from: 0)
        try? Data((a + b).utf8).write(to: dir)
        let (two, _) = newCars(in: dir, from: read)
        check("half-written line", one.count == 1 && two.map(\.model) == ["Ford Transit Connect"])
        check("every drawing", CarShape.allCases.allSatisfy { !$0.art.body.isEmpty && !$0.art.head.isEmpty && $0.art.wheels.count == 2 })
        return fails
    }
}

extension ELM {
    /// The car's 17-character VIN from its answer to 0902, or nil when it is missing, cut short or mixed up.
    static func vin(_ text: String) -> String? {
        var bytes: [UInt8] = []
        for line in text.elmLines {
            let words = line.split(separator: " ").drop { $0.hasSuffix(":") }
            let b = words.compactMap { $0.count == 2 ? UInt8($0, radix: 16) : nil }
            guard b.count == words.count else { continue }   // the length line, or an error
            bytes += b.starts(with: [0x49, 0x02]) ? Array(b.dropFirst(3)) : b
        }
        let vin = String(decoding: bytes.filter { $0 != 0 }, as: UTF8.self)
        return vin.range(of: "^[A-HJ-NPR-Z0-9]{17}$", options: .regularExpression) == nil ? nil : vin
    }

    /// Headers must be off, and the car's protocol already found.
    func vin() -> String? { Self.vin(send("0902", timeout: 3)) }
}

// MARK: - Drawing

/// A path from a 370 × 150 drawing, stretched to the view's width.
private struct Part: Shape {
    let path: Path
    func path(in r: CGRect) -> Path { path.applying(CGAffineTransform(scaleX: r.width / 370, y: r.width / 370)) }
}

/// One car from the side. Without a shape it stands under its dust cover.
struct CarView: View, Equatable {
    let shape: CarShape?
    var paint = Paint.blue
    var lights = false

    static let tire = Color(red: 0.08, green: 0.06, blue: 0.05), alloy = Color(red: 0.81, green: 0.79, blue: 0.74)

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / 370
            ZStack(alignment: .topLeading) {
                if let art = shape?.art { bare(art, k).transition(.opacity) } else { covered(k).transition(.move(edge: .top).combined(with: .opacity)) }
            }
            .animation(.uncover, value: shape)
        }
        .aspectRatio(370 / 150, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func bare(_ art: CarArt, _ k: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Part(path: art.body).fill(paint.color).animation(.plugd, value: paint)
            Part(path: art.body).fill(Self.shade)
            Part(path: art.arches).fill(Self.tire)
            Part(path: art.trim).fill(Self.tire)
            Part(path: art.glass).fill(Color(red: 0.105, green: 0.13, blue: 0.15))
            Part(path: art.lines).stroke(.black.opacity(0.32), style: StrokeStyle(lineWidth: 2 * k, lineCap: .round))
            ZStack(alignment: .topLeading) {
                Part(path: art.head).fill(lights ? Theme.headlight : Color(red: 0.93, green: 0.91, blue: 0.86))
                Part(path: art.tail).fill(Color(red: lights ? 0.95 : 0.68, green: lights ? 0.25 : 0.2, blue: 0.16))
            }
            .clipShape(Part(path: art.body)).animation(.lights, value: lights)
            Part(path: art.shine).fill(.white.opacity(0.14))
            Part(path: art.body).stroke(.white.opacity(0.2), lineWidth: 1.5 * k)
            ForEach(art.wheels, id: \.self) { wheel(art.radius, k).offset(x: ($0 - art.radius) * k, y: (150 - 2 * art.radius) * k) }
        }
    }

    private func covered(_ k: CGFloat) -> some View {
        let art = CarShape.cover
        return ZStack(alignment: .topLeading) {
            ForEach(art.wheels, id: \.self) { wheel(art.radius, k).offset(x: ($0 - art.radius) * k, y: (150 - 2 * art.radius) * k) }
            Part(path: art.body).fill(Color(red: 0.76, green: 0.69, blue: 0.59))
            Part(path: art.body).fill(Self.shade)
            Part(path: art.lines).stroke(Color(red: 0.23, green: 0.15, blue: 0.09).opacity(0.22), style: StrokeStyle(lineWidth: 2.5 * k, lineCap: .round))
            Part(path: art.shine).fill(.white.opacity(0.14))
            // The headlight glows through the cloth.
            Ellipse().fill(RadialGradient(colors: [Theme.headlight, Theme.headlight.opacity(0)], center: .center, startRadius: 0, endRadius: 20 * k))
                .frame(width: 44 * k, height: 34 * k).offset(x: 322 * k, y: 88 * k)
                .opacity(lights ? 0.9 : 0).animation(.lights, value: lights)
        }
    }

    private static let shade = LinearGradient(stops: [.init(color: .white.opacity(0.14), location: 0), .init(color: .clear, location: 0.45), .init(color: .black.opacity(0.28), location: 1)],
                                              startPoint: .top, endPoint: .bottom)

    private func wheel(_ r: CGFloat, _ k: CGFloat) -> some View {
        ZStack {
            Circle().fill(Self.tire)
            Circle().fill(Self.alloy).padding(r * 0.3 * k)
            ForEach(0..<5, id: \.self) { i in
                Capsule().fill(Self.tire).frame(width: 3.6 * k, height: r * 0.42 * k).offset(y: -r * 0.37 * k).rotationEffect(.degrees(Double(i) * 72))
            }
        }
        .frame(width: 2 * r * k, height: 2 * r * k)
    }
}
