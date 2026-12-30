#!/data/data/com.termux/files/usr/bin/bash
# Termux 一键初始化 + 自检。成功末行输出 "RESULT: PASS"，否则 "RESULT: FAIL" 且退出码非 0。
set -u
export DEBIAN_FRONTEND=noninteractive
PKGS="git openssh python nodejs curl"
FAILS=0

step() { printf '\n==> %s\n' "$1"; }
retry() { # retry <次数> <命令...>
  local n=$1; shift
  for i in $(seq 1 "$n"); do "$@" && return 0; echo "重试 $i/$n ..."; sleep 3; done
  return 1
}

step "更新软件源并升级"
SRC=/data/data/com.termux/files/usr/etc/apt/sources.list
update_ok() { retry 2 pkg update -y -o Dpkg::Options::=--force-confnew; }
if ! update_ok; then
  # 默认源不可达时，依次尝试国内镜像
  for m in mirrors.tuna.tsinghua.edu.cn/termux/apt mirrors.ustc.edu.cn/termux/apt mirrors.bfsu.edu.cn/termux/apt; do
    echo "切换镜像: $m"
    [ -f "$SRC" ] && cp -f "$SRC" "$SRC.orig" 2>/dev/null
    echo "deb https://$m/termux-main stable main" > "$SRC"
    update_ok && break
  done
fi
update_ok || { echo "update 失败：所有源都不可达（检查手机网络/VPN）"; exit 1; }
retry 2 pkg upgrade -y -o Dpkg::Options::=--force-confnew || { echo "upgrade 失败"; exit 1; }

step "安装软件: $PKGS"
retry 3 pkg install -y $PKGS || { echo "install 失败"; exit 1; }

step "写入行为规范（给终端里的 AI 助手读取）"
mkdir -p "$HOME"
cat > "$HOME/AGENTS.md" <<'EOF'
# 通用行为规范（负责到底）
- 做任何事必须负责到底：交付前自己端到端验证真实功能跑通。
- HTTP 200 / 命令返回 0 不算跑通，必须验证实际结果。
- 一次性必成；做不到时给出精确的配置请求（做什么/在哪/如何验证）。
- 对用户用简短中文标题式说明，英文术语附中文注释。
EOF

step "自检"
check() { # check <名称> <命令>
  local name=$1; shift
  if out=$("$@" 2>&1); then printf 'PASS  %-8s %s\n' "$name" "$(echo "$out" | head -1)"
  else printf 'FAIL  %-8s %s\n' "$name" "$out"; FAILS=$((FAILS+1)); fi
}
check git     git --version
check ssh     ssh -V
check python  python -c 'print("python", __import__("sys").version.split()[0])'
check node    node -e 'console.log("node", process.version)'
check pip     python -m pip --version
check 运算    python -c 'assert sum(range(101))==5050; print("5050 ok")'
check 文件    sh -c 'f=$(mktemp) && echo ok >"$f" && grep -q ok "$f" && rm "$f" && echo rw-ok'
check 规范    grep -q "负责到底" "$HOME/AGENTS.md"
check git仓库 sh -c 'd=$(mktemp -d) && cd "$d" && git init -q && git -c commit.gpgsign=false -c user.name=t -c user.email=t@t commit -q --allow-empty -m t && git log --oneline | head -1'

if [ "$FAILS" -eq 0 ]; then echo; echo "RESULT: PASS"; exit 0; fi
echo; echo "RESULT: FAIL ($FAILS 项失败)"; exit 1
