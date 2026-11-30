; Windows 全体の Emacs 風キー割り当て (旧 PowerToys Keyboard Manager の置き換え)。
; home-manager (modules/wsl の home.activation.autohotkey) が Startup フォルダにコピーする。
; Windows 側で直接編集しても次の nixos-rebuild switch で上書きされる。
; 経緯と運用は docs/autohotkey.md。
#Requires AutoHotkey v2.0
#SingleInstance Force

; Linux 側のアプリには Ctrl キーをそのまま渡す。PowerToys はアプリの除外を書けず、
; WSLg の Emacs に C-e が <end>、C-x C-f が C-x <right> として届いていた。
GroupAdd "linux", "ahk_exe msrdc.exe"          ; WSLg のウィンドウ (RDP RAIL)
GroupAdd "linux", "ahk_exe noctty.exe"
GroupAdd "linux", "ahk_exe ghostty.exe"
GroupAdd "linux", "ahk_exe WindowsTerminal.exe"

#HotIf !WinActive("ahk_group linux")
; 左 Ctrl だけを対象にする (PowerToys の設定と同じ)。Shift 付きは選択として送る
; (PowerToys の exactMatch: false 相当)。
<^a::Send "{Home}"
<^+a::Send "+{Home}"
<^e::Send "{End}"
<^+e::Send "+{End}"
<^b::Send "{Left}"
<^+b::Send "+{Left}"
<^f::Send "{Right}"
<^+f::Send "+{Right}"
<^n::Send "{Down}"
<^+n::Send "+{Down}"
<^p::Send "{Up}"
<^+p::Send "+{Up}"

; Ctrl+A / Ctrl+F を上で潰しているので、全選択と検索は Win+Shift で送る。
; Send は押されている Win / Shift を一時的に離してから Ctrl+A / Ctrl+F を送る。
<#<+a::Send "^a"
<#<+f::Send "^f"
#HotIf

; Edge のタブ移動 (k-2 の xremap と同じ Ctrl+H / Ctrl+L) とアドレスバー (Alt+L)。
#HotIf WinActive("ahk_exe msedge.exe")
<^h::Send "^+{Tab}"
<^l::Send "^{Tab}"
<!l::Send "^l"
#HotIf
