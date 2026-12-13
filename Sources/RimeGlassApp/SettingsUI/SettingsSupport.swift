import Foundation
import Observation
import RimeGlassCore
import SwiftUI

@MainActor
@Observable
final class SettingsFallbackState {
    static let shared = SettingsFallbackState()
    var config: FrontendConfig = .default
}

@MainActor
enum SettingsConfigBridge {
    static var currentConfig: FrontendConfig {
        AppDelegate.shared?.frontendConfig ?? SettingsFallbackState.shared.config
    }

    static func update(_ mutate: (inout FrontendConfig) -> Void) {
        if let delegate = AppDelegate.shared {
            delegate.updateFrontendConfig(mutate)
        } else {
            mutate(&SettingsFallbackState.shared.config)
        }
    }

    static func save(_ config: FrontendConfig) {
        if let delegate = AppDelegate.shared {
            delegate.saveFrontendConfig(config)
        } else {
            SettingsFallbackState.shared.config = config
        }
    }

    static func binding<Value: Sendable>(
        get read: @escaping @Sendable (FrontendConfig) -> Value,
        set write: @escaping @Sendable (inout FrontendConfig, Value) -> Void
    ) -> Binding<Value> {
        Binding(
            get: {
                MainActor.assumeIsolated {
                    read(currentConfig)
                }
            },
            set: { newValue in
                MainActor.assumeIsolated {
                    update { config in
                        write(&config, newValue)
                    }
                }
            }
        )
    }
}

struct SquirrelSkinPreset: Identifiable, Sendable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let yaml: String

    static let builtInPresets: [SquirrelSkinPreset] = [
        SquirrelSkinPreset(
            id: "aqua",
            title: "碧水 Aqua",
            subtitle: "经典 macOS 晴蓝高亮",
            yaml: """
            aqua:
              name: "碧水 / Aqua"
              author: "佛振 <chen.sst@gmail.com>"
              color_format: abgr
              color_space: srgb
              back_color: 0xEEFAFAFA
              border_color: 0xFFD0D0D0
              text_color: 0xFF606060
              hilited_text_color: 0xFF000000
              candidate_text_color: 0xFF1F1F1F
              hilited_candidate_back_color: 0xFFE67D00
              hilited_candidate_text_color: 0xFFFFFFFF
              label_color: 0xFF888888
              hilited_candidate_label_color: 0xFFDCEBFF
              comment_text_color: 0xFF8E8E93
              hilited_comment_text_color: 0xFFE6F0FF
              corner_radius: 12
              hilited_corner_radius: 8
            """
        ),
        SquirrelSkinPreset(
            id: "nord",
            title: "远山 Nord",
            subtitle: "极光冷灰蓝 · Display P3",
            yaml: """
            nord:
              name: "远山 / Nord"
              author: Mirtle
              color_format: rgba
              color_space: display_p3
              back_color: 0x2E3440EB
              border_color: 0x4C566A99
              text_color: 0xD8DEE9FF
              hilited_text_color: 0x88C0D0FF
              candidate_text_color: 0xECEFF4FF
              hilited_candidate_back_color: 0x5E81ACFF
              hilited_candidate_text_color: 0xFFFFFFFF
              label_color: 0x81A1C1FF
              hilited_candidate_label_color: 0xECEFF4FF
              comment_text_color: 0x9AA7B8FF
              hilited_comment_text_color: 0xE5E9F0FF
              corner_radius: 14
              hilited_corner_radius: 10
            """
        ),
        SquirrelSkinPreset(
            id: "purity",
            title: "墨池 Purity",
            subtitle: "深邃暗夜质感 · Display P3",
            yaml: """
            purity:
              name: "墨池 / Purity"
              author: RimeGlass
              color_format: argb
              color_space: display_p3
              back_color: 0xE81C1E24
              border_color: 0x40FFFFFF
              text_color: 0xFFA6ACCD
              hilited_text_color: 0xFFFFFFFF
              candidate_text_color: 0xFFE6EAF5
              hilited_candidate_back_color: 0xFF3B4258
              hilited_candidate_text_color: 0xFFFFFFFF
              label_color: 0xFF7E85A3
              hilited_candidate_label_color: 0xFFC5CEE8
              comment_text_color: 0xFF8B93B3
              hilited_comment_text_color: 0xFFD7DCF0
              corner_radius: 16
              hilited_corner_radius: 10
            """
        ),
        SquirrelSkinPreset(
            id: "mint",
            title: "微信绿 Mint",
            subtitle: "清澈素白与翠绿选中胶囊",
            yaml: """
            mint:
              name: "微信绿 / Mint"
              author: RimeGlass
              color_format: argb
              color_space: srgb
              back_color: 0xF0FFFFFF
              border_color: 0x3307C160
              text_color: 0xFF576B95
              hilited_text_color: 0xFF1A1A1A
              candidate_text_color: 0xFF1E1E1E
              hilited_candidate_back_color: 0xFF07C160
              hilited_candidate_text_color: 0xFFFFFFFF
              label_color: 0xFF8C8C8C
              hilited_candidate_label_color: 0xFFE8FFF2
              comment_text_color: 0xFF888888
              hilited_comment_text_color: 0xFFDFFFEA
              corner_radius: 14
              hilited_corner_radius: 9
            """
        )
    ]
}
