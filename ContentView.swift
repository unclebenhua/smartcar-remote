//
//  ContentView.swift
//  智能小车 iOS 遥控界面
//
//  【模式二】把指令封装成按钮：前进/后退/左转/右转/停止，速度可调。
//  【模式一】输入一个数字(cm)，点"前进" → 发 $M,1 + $T,<cm>，走满即停。
//  所有指令由 TCPServer.send 自动补换行，用户无需关心 \n。
//

import SwiftUI

struct ContentView: View {
    @StateObject private var server = TCPServer()

    // 模式一：里程输入（cm）
    @State private var distanceCM: String = "50"
    // 模式二：速度百分比 0~100（STM32 端按百分比换算 PWM）
    @State private var speed: Double = 60
    // 爆破二次确认
    @State private var showFireConfirm = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 18) {

                    // ===== 连接状态卡 =====
                    statusCard

                    // ===== 未连接提示 =====
                    if !server.connected {
                        hintCard
                    }

                    // ===== 模式一：定点前进 =====
                    modeOneCard

                    // ===== 模式二：方向遥控 =====
                    modeTwoCard

                    // ===== 日志 =====
                    logCard
                }
                .padding()
            }
            .navigationTitle("小车遥控")
            .navigationBarItems(trailing: Button(server.connected ? "断开" : "重连") {
                if server.connected { server.stop() } else { server.start() }
            })
            .onAppear { server.start() }   // 进界面自动开始监听
            .alert(isPresented: $showFireConfirm) {
                Alert(
                    title: Text("确认请求引爆"),
                    message: Text("将发送爆破请求，最终由 STM32 按「友军≥30cm 且 敌军<15cm」判定。确定发送？"),
                    primaryButton: .destructive(Text("发送")) { server.send("$C,b,0") },
                    secondaryButton: .cancel()
                )
            }
        }
    }

    //==================== 状态卡 ====================
    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(server.connected ? Color.green : Color.orange)
                    .frame(width: 12, height: 12)
                Text(server.status)
                    .font(.headline)
            }
            Text("手机开热点 → App 监听 \(server.listenPort) → ESP 连入后即可遥控")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
    }

    //==================== 未连接提示 ====================
    private var hintCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("连接步骤").font(.headline)
            Text("""
            1. iPhone 打开个人热点，开启「最大兼容性」(2.4GHz)
            2. 小车上电，esp.c 会自动连热点并接入 8080
            3. 上方出现绿点「ESP 已连接」后即可用下方按钮
            """)
            .font(.subheadline)
            .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
    }

    //==================== 模式一 ====================
    private var modeOneCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("模式一 · 定点前进（厘米）").font(.headline)
            HStack {
                TextField("输入厘米数", text: $distanceCM)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                Button("前进") {
                    let cm = distanceCM.trimmingCharacters(in: .whitespaces)
                    guard Double(cm) != nil else { return }
                    // 先切模式1，再设里程；间隔发送避免两帧混淆
                    server.sendSequence(["$M,1", "$T,\(cm)"])
                }
                .buttonStyle(.borderedProminent)
            }
            Text("例：输入 100 点前进 → 小车直行 100cm 后自动停车")
                .font(.caption).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
    }

    //==================== 模式二 ====================
    private var modeTwoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("模式二 · 方向遥控").font(.headline)
                Spacer()
                Button("切到模式二") { server.send("$M,2") }
                    .buttonStyle(.bordered)
            }

            // 速度滑块：0~100%，对应 STM32 的 $C 百分比参数
            HStack {
                Text("速度")
                Slider(value: $speed, in: 0...100, step: 5)
                Text("\(Int(speed))%").monospacedDigit()
            }

            // 方向盘：上前进、左转/停止/右转、下后退
            VStack(spacing: 10) {
                driveButton(title: "▲ 前进", system: "arrow.up", color: .blue) {
                    server.send("$C,F,\(Int(speed))")
                }
                HStack(spacing: 10) {
                    driveButton(title: "左转", system: "arrow.left", color: .orange) {
                        server.send("$C,L,\(Int(speed))")
                    }
                    driveButton(title: "停止", system: "stop.circle", color: .gray) {
                        server.send("$C,S,0")
                    }
                    driveButton(title: "右转", system: "arrow.right", color: .orange) {
                        server.send("$C,R,\(Int(speed))")
                    }
                }
                driveButton(title: "▼ 后退", system: "arrow.down", color: .blue) {
                    server.send("$C,B,\(Int(speed))")
                }
            }

            // 爆破请求（二次确认，最终仍由 STM32 判定）
            Button {
                showFireConfirm = true
            } label: {
                Label("请求引爆（安全判定）", systemImage: "exclamationmark.triangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
    }

    //==================== 日志 ====================
    private var logCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("收发日志").font(.headline)
                Spacer()
                Button("清空") { server.messages.removeAll() }
                    .buttonStyle(.bordered)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(server.messages, id: \.self) { line in
                        Text(line)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(height: 150)
            .padding(8)
            .background(Color.black.opacity(0.85))
            .cornerRadius(8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
    }

    //==================== 方向按钮通用组件 ====================
    private func driveButton(title: String, system: String, color: Color,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: system).font(.title2)
                Text(title).font(.caption)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(color)
            .foregroundColor(.white)
            .cornerRadius(10)
        }
    }
}
