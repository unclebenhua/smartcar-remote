//
//  TCPServer.swift
//  手机作为 TCP Server 监听 8080，等 ESP-01S 连入，收发透传数据。
//
//  用 Apple 原生 Network.framework（NWListener + NWConnection），无需第三方库。
//  所有 @Published 状态更新都切回主线程，SwiftUI 才能正确刷新。
//

import Foundation
import Network
import SwiftUI
import Combine

class TCPServer: ObservableObject {
    // ---- 供 UI 绑定的状态 ----
    @Published var status: String = "未启动"        // 连接状态文案
    @Published var connected: Bool = false          // ESP 是否连入
    @Published var messages: [String] = []          // 收发日志（→ 发出 / ← 收到）
    @Published var listenPort: UInt16 = 8080        // 监听端口，与 esp.c 一致

    private var listener: NWListener?
    private var connection: NWConnection?
    private let q = DispatchQueue(label: "tcp.server", qos: .userInitiated)

    //==================== 监听 / 断开 ====================
    func start() {
        stop()
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        guard let port = NWEndpoint.Port(rawValue: listenPort) else {
            appendLog("! 端口非法")
            return
        }
        do {
            listener = try NWListener(using: params, on: port)
        } catch {
            setStatus("监听失败: \(error.localizedDescription)")
            return
        }
        // 监听状态回调
        listener?.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                self.setStatus("等待 ESP 连接 · 端口 \(self.listenPort)")
                self.appendLog("← 开始监听 \(self.listenPort)")
            case .failed(let err):
                self.setStatus("监听失败: \(err.localizedDescription)")
                self.setConnected(false)
            case .cancelled:
                self.setStatus("未启动")
                self.setConnected(false)
            default:
                break
            }
        }
        // 新连接接入
        listener?.newConnectionHandler = { [weak self] newConn in
            guard let self = self else { return }
            // 只保留一个 ESP 连接，旧的踢掉（避免上一轮残留连接发错对象）
            self.connection?.cancel()
            self.connection = newConn
            newConn.start(queue: self.q)
            self.setConnected(true)
            self.setStatus("ESP 已连接")
            self.appendLog("← ESP 接入")
            self.receiveLoop(on: newConn)
        }
        listener?.start(queue: q)
        setStatus("启动中…")
    }

    func stop() {
        connection?.cancel()
        connection = nil
        listener?.cancel()
        listener = nil
        setConnected(false)
        setStatus("未启动")
    }

    //==================== 发送指令 ====================
    /// 统一发送口：自动补换行 \n —— 这是关键，避免手动发指令忘加换行导致 STM32 不解析
    func send(_ command: String) {
        guard connected, let conn = connection else {
            appendLog("! 未连接，指令未发送")
            return
        }
        let line = command.hasSuffix("\n") ? command : command + "\n"
        guard let data = line.data(using: .utf8) else { return }
        conn.send(content: data, completion: .contentProcessed { [weak self] err in
            guard let self = self else { return }
            if let err = err {
                self.appendLog("! 发送失败: \(err.localizedDescription)")
                self.setConnected(false)
                self.setStatus("连接断开")
            } else {
                self.appendLog("→ \(command)")
            }
        })
    }

    /// 依次发多条指令（切模式 + 设里程），每条间隔 120ms，避免固件的成帧逻辑混淆两帧
    func sendSequence(_ commands: [String]) {
        for (i, cmd) in commands.enumerated() {
            q.asyncAfter(deadline: .now() + Double(i) * 0.12) { [weak self] in
                self?.send(cmd)
            }
        }
    }

    //==================== 接收 ====================
    private func receiveLoop(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, !data.isEmpty,
               let text = String(data: data, encoding: .utf8) {
                // 一包可能含多行（#ACK + #S），按行拆开显示
                for line in text.split(separator: "\n") {
                    let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { self.appendLog("← \(t)") }
                }
            }
            if let error = error {
                self.appendLog("! 连接错误: \(error.localizedDescription)")
                self.setConnected(false)
                self.setStatus("连接断开")
                return
            }
            if isComplete {
                self.appendLog("← ESP 断开")
                self.setConnected(false)
                self.setStatus("ESP 已断开")
                return
            }
            self.receiveLoop(on: conn)
        }
    }

    //==================== 主线程刷新工具 ====================
    private func setStatus(_ s: String) {
        DispatchQueue.main.async { self.status = s }
    }
    private func setConnected(_ b: Bool) {
        DispatchQueue.main.async { self.connected = b }
    }
    private func appendLog(_ line: String) {
        DispatchQueue.main.async {
            self.messages.append(line)
            if self.messages.count > 200 {
                self.messages.removeFirst(self.messages.count - 200)
            }
        }
    }
}
