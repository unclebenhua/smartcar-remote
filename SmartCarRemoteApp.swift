//
//  SmartCarRemoteApp.swift
//  智能小车 iOS 遥控 App —— 入口
//
//  【原理】iOS 没有标准串口 API，本 App 通过 TCP 透传间接实现"串口调试"：
//    手机开热点 → 本 App 作为 TCP Server 监听 8080 → ESP-01S(STA) 连入
//    → ESP 把收到的 TCP 数据从串口发给 STM32 → 等效于无线串口调试助手。
//  【编译】用 Xcode 新建 iOS App 项目，把本目录 3 个 .swift 文件拖进去即可，
//          详见 README_编译安装说明.md
//

import SwiftUI

@main
struct SmartCarRemoteApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
