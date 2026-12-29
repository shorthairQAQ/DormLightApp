import SwiftUI
import UIKit

// MARK: - 固件状态数据模型 (与 DormLight.ino v2.1 JSON 完全对应)

struct DormLightState: Codable, Equatable {
    var ver: String = "2.1.0"
    var time: String = "--:--:--"
    var date: String = "----/--/--"
    var dow: Int = 0
    var rtcOk: Bool = true
    var rtcNeedsSync: Bool = false
    var wifiOn: Bool = true
    var bleConn: Bool = false

    var mode: String = "off"
    var lastMode: String = "study"
    var bri: Int = 180
    var sunrisePct: Int = 0
    var timerSec: Int = 0

    var alarmOn: Bool = false
    var alarmTime: String = "07:30"
    var alarmRepeat: Bool = true
    var alarmDays: Int = 127
    var leadMin: Int = 10
    var holdMin: Int = 30
    var sunriseZone: Int = 0
    var nextSec: Int = -1

    var studyZone: Int = 0
    var studyBright: Int = 180
    var studyKelvin: Int = 4000

    var customR: Int = 255
    var customG: Int = 140
    var customB: Int = 60
    var customBright: Int = 180
    var customZone: Int = 0

    var wall: [Int] = [255, 140, 40, 255]
    var desk: [Int] = [255, 232, 200, 255]
    var grad1: [Int] = [255, 90, 20]
    var grad2: [Int] = [110, 60, 255]
    var gradBright: Int = 180
    var gradSpeed: Int = 0

    var nightBright: Int = 16
    var ambientFx: Int = 0
    var ambientBright: Int = 160
    var ambientSpeed: Int = 50

    var splitIdx: Int = 114
    var swapZone: Bool = false
    var maxMa: Int = 2500

    var maskOn: Bool = false
    var maskStart: Int = 110
    var maskEnd: Int = 116
    var numLeds: Int = 180

    var isOn: Bool {
        mode != "off"
    }

    /// 亮度百分比 (1..100)
    var brightnessPercent: Int {
        max(1, min(100, Int(round(Double(bri) / 255.0 * 100.0))))
    }

    /// 供顶部氛围光晕、电源键和亮度条显示的当前主色
    var accentColor: Color {
        switch mode {
        case "study":
            return Color.fromKelvin(studyKelvin)
        case "custom":
            return Color.fromRGB(customR, customG, customB)
        case "dual":
            return Color.fromRGB(wall.safe(0, 255), wall.safe(1, 140), wall.safe(2, 40))
        case "gradient":
            return Color.fromRGB(grad1.safe(0, 255), grad1.safe(1, 90), grad1.safe(2, 20))
        case "night":
            return Color.fromRGB(255, 148, 56)
        case "ambient":
            switch ambientFx {
            case 0: return Color.fromRGB(96, 178, 255)
            case 1: return Color.fromRGB(196, 118, 255)
            case 2: return Color.fromRGB(255, 120, 40)
            case 3: return Color.fromRGB(customR, customG, customB)
            default: return Color.fromRGB(255, 212, 130)
            }
        case "sunrise", "preview":
            return Color.fromRGB(255, 175, 65)
        default:
            return Color.fromKelvin(studyKelvin)
        }
    }

    var modeDisplayTitle: String {
        switch mode {
        case "off":      return "已关灯"
        case "study":    return "\(studyKelvin)K 白光"
        case "custom":   return "自由彩光"
        case "dual":     return "双区独立配色"
        case "gradient": return gradSpeed > 0 ? "双色流动渐变" : "双色静态渐变"
        case "night":    return "起夜微光"
        case "ambient":  return AmbientEffect.allCases[safe: ambientFx]?.name ?? "氛围动效"
        case "sunrise":  return "日出唤醒中 \(sunrisePct)%"
        case "preview":  return "日出预览中 \(sunrisePct)%"
        default:         return "已连接"
        }
    }

    // 兼容旧版 v2.0 固件（缺少 bri / maskOn 等新字段时自动使用默认值）
    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ver           = (try? c.decode(String.self, forKey: .ver)) ?? "2.0.0"
        time          = (try? c.decode(String.self, forKey: .time)) ?? "--:--:--"
        date          = (try? c.decode(String.self, forKey: .date)) ?? "----/--/--"
        dow           = (try? c.decode(Int.self, forKey: .dow)) ?? 0
        rtcOk         = (try? c.decode(Bool.self, forKey: .rtcOk)) ?? true
        rtcNeedsSync  = (try? c.decode(Bool.self, forKey: .rtcNeedsSync)) ?? false
        wifiOn        = (try? c.decode(Bool.self, forKey: .wifiOn)) ?? true
        bleConn       = (try? c.decode(Bool.self, forKey: .bleConn)) ?? false

        mode          = (try? c.decode(String.self, forKey: .mode)) ?? "off"
        lastMode      = (try? c.decode(String.self, forKey: .lastMode)) ?? "study"
        studyBright   = (try? c.decode(Int.self, forKey: .studyBright)) ?? 180
        bri           = (try? c.decode(Int.self, forKey: .bri)) ?? studyBright
        sunrisePct    = (try? c.decode(Int.self, forKey: .sunrisePct)) ?? 0
        timerSec      = (try? c.decode(Int.self, forKey: .timerSec)) ?? 0

        alarmOn       = (try? c.decode(Bool.self, forKey: .alarmOn)) ?? false
        alarmTime     = (try? c.decode(String.self, forKey: .alarmTime)) ?? "07:30"
        alarmRepeat   = (try? c.decode(Bool.self, forKey: .alarmRepeat)) ?? true
        alarmDays     = (try? c.decode(Int.self, forKey: .alarmDays)) ?? 127
        leadMin       = (try? c.decode(Int.self, forKey: .leadMin)) ?? 10
        holdMin       = (try? c.decode(Int.self, forKey: .holdMin)) ?? 30
        sunriseZone   = (try? c.decode(Int.self, forKey: .sunriseZone)) ?? 0
        nextSec       = (try? c.decode(Int.self, forKey: .nextSec)) ?? -1

        studyZone     = (try? c.decode(Int.self, forKey: .studyZone)) ?? 0
        studyKelvin   = (try? c.decode(Int.self, forKey: .studyKelvin)) ?? 4000

        customR       = (try? c.decode(Int.self, forKey: .customR)) ?? 255
        customG       = (try? c.decode(Int.self, forKey: .customG)) ?? 140
        customB       = (try? c.decode(Int.self, forKey: .customB)) ?? 60
        customBright  = (try? c.decode(Int.self, forKey: .customBright)) ?? bri
        customZone    = (try? c.decode(Int.self, forKey: .customZone)) ?? 0

        wall          = (try? c.decode([Int].self, forKey: .wall)) ?? [255, 140, 40, 255]
        desk          = (try? c.decode([Int].self, forKey: .desk)) ?? [255, 232, 200, 255]
        grad1         = (try? c.decode([Int].self, forKey: .grad1)) ?? [255, 90, 20]
        grad2         = (try? c.decode([Int].self, forKey: .grad2)) ?? [110, 60, 255]
        gradBright    = (try? c.decode(Int.self, forKey: .gradBright)) ?? bri
        gradSpeed     = (try? c.decode(Int.self, forKey: .gradSpeed)) ?? 0

        nightBright   = (try? c.decode(Int.self, forKey: .nightBright)) ?? 16
        ambientFx     = (try? c.decode(Int.self, forKey: .ambientFx)) ?? 0
        ambientBright = (try? c.decode(Int.self, forKey: .ambientBright)) ?? bri
        ambientSpeed  = (try? c.decode(Int.self, forKey: .ambientSpeed)) ?? 50

        splitIdx      = (try? c.decode(Int.self, forKey: .splitIdx)) ?? 114
        swapZone      = (try? c.decode(Bool.self, forKey: .swapZone)) ?? false
        maxMa         = (try? c.decode(Int.self, forKey: .maxMa)) ?? 2500

        maskOn        = (try? c.decode(Bool.self, forKey: .maskOn)) ?? false
        maskStart     = (try? c.decode(Int.self, forKey: .maskStart)) ?? 110
        maskEnd       = (try? c.decode(Int.self, forKey: .maskEnd)) ?? 116
        numLeds       = (try? c.decode(Int.self, forKey: .numLeds)) ?? 180
    }
}

// MARK: - 枚举与预设定义

enum LightSubTab: String, CaseIterable, Identifiable {
    case white = "白光"
    case color = "彩光"
    case dual  = "双区"
    case fx    = "动效"
    var id: String { rawValue }
}

enum AmbientEffect: Int, CaseIterable, Identifiable {
    case meteor   = 0
    case rainbow  = 1
    case campfire = 2
    case breathe  = 3
    case twinkle  = 4

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .meteor:   return "流星追逐"
        case .rainbow:  return "彩虹呼吸"
        case .campfire: return "壁炉篝火"
        case .breathe:  return "纯色呼吸"
        case .twinkle:  return "温暖星空"
        }
    }

    var subtitle: String {
        switch self {
        case .meteor:   return "流光拖尾划过床架"
        case .rainbow:  return "柔和幻彩缓慢流动"
        case .campfire: return "温暖跳动烛火氛围"
        case .breathe:  return "用彩光主色深呼吸"
        case .twinkle:  return "随机暖金星点微闪"
        }
    }

    var symbol: String {
        switch self {
        case .meteor:   return "sparkles"
        case .rainbow:  return "rainbow"
        case .campfire: return "flame.fill"
        case .breathe:  return "aqi.medium"
        case .twinkle:  return "moon.stars.fill"
        }
    }

    var tint: Color {
        switch self {
        case .meteor:   return Color.fromRGB(96, 178, 255)
        case .rainbow:  return Color.fromRGB(196, 118, 255)
        case .campfire: return Color.fromRGB(255, 118, 42)
        case .breathe:  return Color.fromRGB(255, 168, 76)
        case .twinkle:  return Color.fromRGB(255, 214, 128)
        }
    }
}

struct QuickColorSwatch: Identifiable {
    let id = UUID()
    let name: String
    let r: Int
    let g: Int
    let b: Int
    var color: Color { Color.fromRGB(r, g, b) }
}

let kQuickColorSwatches: [QuickColorSwatch] = [
    QuickColorSwatch(name: "落日橙", r: 255, g: 110, b: 35),
    QuickColorSwatch(name: "蜜桃金", r: 255, g: 175, b: 85),
    QuickColorSwatch(name: "樱花粉", r: 255, g: 95,  b: 165),
    QuickColorSwatch(name: "赛博紫", r: 145, g: 70,  b: 255),
    QuickColorSwatch(name: "冰川蓝", r: 60,  g: 175, b: 255),
    QuickColorSwatch(name: "薄荷绿", r: 60,  g: 225, b: 145),
]

// MARK: - 颜色与数组辅助工具

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension Array where Element == Int {
    func safe(_ index: Int, _ fallback: Int) -> Int {
        indices.contains(index) ? self[index] : fallback
    }
}

extension Color {
    static let amberGlow = Color(red: 0.99, green: 0.72, blue: 0.28)

    static func fromRGB(_ r: Int, _ g: Int, _ b: Int) -> Color {
        Color(
            red: Double(max(0, min(255, r))) / 255.0,
            green: Double(max(0, min(255, g))) / 255.0,
            blue: Double(max(0, min(255, b))) / 255.0
        )
    }

    static func fromKelvin(_ kelvin: Int) -> Color {
        let t = max(0.0, min(1.0, Double(kelvin - 2700) / Double(6500 - 2700)))
        if t < 0.5 {
            let p = t * 2.0
            let r = 255.0
            let g = 160.0 + (232.0 - 160.0) * p
            let b = 68.0  + (188.0 - 68.0)  * p
            return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
        } else {
            let p = (t - 0.5) * 2.0
            let r = 255.0 - (255.0 - 218.0) * p
            let g = 232.0 + (238.0 - 232.0) * p
            let b = 188.0 + (255.0 - 188.0) * p
            return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
        }
    }

    func toRGBInt() -> (Int, Int, Int) {
        let ui = UIColor(self)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (
            max(0, min(255, Int(round(r * 255)))),
            max(0, min(255, Int(round(g * 255)))),
            max(0, min(255, Int(round(b * 255))))
        )
    }

    static func rgbFromHSB(hue: Double, saturation: Double, brightness: Double = 1.0) -> (Int, Int, Int) {
        let ui = UIColor(hue: CGFloat(hue), saturation: CGFloat(saturation), brightness: CGFloat(brightness), alpha: 1.0)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (
            max(0, min(255, Int(round(r * 255)))),
            max(0, min(255, Int(round(g * 255)))),
            max(0, min(255, Int(round(b * 255))))
        )
    }
}

extension ShapeStyle where Self == Color {
    static var amberGlow: Color { Color.amberGlow }
}
