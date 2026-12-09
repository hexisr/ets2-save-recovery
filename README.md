# ETS2 / ATS 联机扣钱恢复

在《欧洲卡车模拟2》或《美国卡车模拟》里，如果你用了改经济数据的 mod（比如「贷款 10 亿不用还」「钱 mod」），进 Convoy 联机后钱可能突然少几百万，甚至贷款状态也被改坏。

好消息是：**游戏在每次进入 Convoy 房间前会自动存一份备份**，目录名是 `save\multiplayer_backup*`。把它恢复出来，钱、车损、贷款状态都会回到联机之前。

这个脚本会找到最新的那份备份，复制成一个新的存档槽 `convoy_recovery`，**只复制，不删除、不覆盖任何东西**。

> 适用于 ETS2（appid 227300）和 ATS（appid 270880）。Windows PowerShell 5.1 及以上。

## 基于什么 / 实现了什么

**基于**：SCS Software 的 ETS2 / ATS 存档结构（`save\multiplayer_backup*`、`game.sii`、`info.sii`）和游戏进入 Convoy 前自动备份的行为；只用 Windows PowerShell 标准库，不依赖第三方模块。

**实现**：

- 自动定位 ETS2 / ATS 的本地档案和 Steam Cloud 档案；
- 在桌面生成带时间戳的安全备份；
- 找出所有 `multiplayer_backup*`，按时间取最新；
- 复制成新的 `convoy_recovery` 存档槽，并改写 `info.sii` 显示名；
- 全程只复制，不删除、不覆盖。

---

## 为什么会扣钱

改经济数据的 mod 只在**单机、你的 mod 生效**时成立。联机时游戏用的是这一局房间（房主/原版）的经济数据，你那份被 mod 改过的贷款就按正常规则开始结算，而且一次性补扣好几期。日志里会出现连续的：

```
<WARNING> Incorrect bank withdraw call
```

退出时如果游戏又存了一次档，扣款就被保存下来，系统的「是否回退进度」提示也不会弹。

---

## 用法

1. **先别开游戏**，尤其别让 Steam 同步。
2. 完全退出 ETS2 / ATS 和 Steam（托盘图标 → 退出）。
3. 右键 `fix-ets2-convoy-deduction.ps1` →「使用 PowerShell 运行」，或：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\fix-ets2-convoy-deduction.ps1
   ```

4. 脚本会依次：

   | 步骤 | 动作 |
   |---|---|
   | 0 | 检查游戏 / Steam 是否已退出 |
   | 1 | 自动找 `Documents\Euro Truck Simulator 2`（含 OneDrive） |
   | 2 | 收集本地 `steam_profiles` / `profiles` 和 Steam Cloud 里的所有档案 |
   | 3 | 在桌面生成带时间戳的安全备份 |
   | 4 | 列出所有 `multiplayer_backup*`，按时间排序 |
   | 5 | 把最新一份复制成 `convoy_recovery`，并改显示名 |

5. 进游戏 → 继续 → 载入游戏 → 选 `convoy recovery (before session)`（或 `multiplayer_backup_1`）。

### 可选参数

```powershell
.\fix-ets2-convoy-deduction.ps1 `
  -ProfileId  <档案目录名> `
  -Ets2Home   "C:\Users\<you>\Documents\Euro Truck Simulator 2" `
  -SteamRoot  "D:\Steam" `
  -BackupRoot "D:\ets2-backup" `
  -Force
```

| 参数 | 说明 |
|---|---|
| `-ProfileId` | 只处理指定档案（默认全部） |
| `-Ets2Home` | 手动指定游戏文档目录 |
| `-SteamRoot` | 手动指定 Steam 安装目录 |
| `-BackupRoot` | 安全备份放哪（默认桌面 `ets2-profile-backup-<时间>`） |
| `-Force` | Steam 还开着也继续（不推荐） |

---

## 恢复后

- 如果 Steam 启动时提示云存档冲突，选 **云端 / 下载（cloud）**，不要选本地上传。
- 恢复会回滚钱、车损和贷款状态到进房前一刻。
- **不要再用这个档案进 Convoy**，只要 mod 改过的贷款还在，下一次联机还会被补扣。
- 想彻底避免：联机前换一个没有经济 mod 的干净档案。

---

## 安全说明

- 脚本只做复制，不删除、不移动、不覆盖任何存档。
- 第一步会在桌面生成完整的安全备份，出问题可以从备份恢复。
- 如果找不到 `multiplayer_backup*`，说明游戏没为这个档案存过进房前备份；只能从游戏内「载入游戏」里找更早的存档。

---

## 引用与声明

- ETS2 / ATS 存档格式与 Convoy 行为来自游戏本身；本项目不是 SCS Software 官方工具，与 SCS 无关联。
- 脚本只读取 / 复制存档，不修改游戏可执行文件，不绕过联机校验。
- 存档结构可能随游戏版本变化；如果字段变化，脚本会跳过而不是强改。

## License

MIT
