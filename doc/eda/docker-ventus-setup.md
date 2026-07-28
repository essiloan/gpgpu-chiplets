# Docker Ventus 容器实例化与 Babel 项目挂载指南

本文档描述如何将镜像 `humber186/ventus:base-latest` 实例化为容器，并把宿主机上的 Babel 工程目录挂载进去，使容器内修改的文件直接写回宿主机。适用对象：需要在本仓库内调用 Ventus GPGPU 工具链（编译器、ISA 模拟器、driver 等）来跑/验证 Babel 设计的人员。

---

## 1. 前置条件

| 项 | 要求 |
|----|------|
| Docker Engine | ≥ 20.10，建议 24.x |
| 用户权限 | 在 `docker` 用户组里，或具备 `sudo` |
| 磁盘 | 容器层 ≥ 20 GB 空闲（解压/构建缓存） |
| 镜像 | `humber186/ventus:base-latest` 已 `docker pull` 完成 |
| 工程就绪 | `git submodule update --init --recursive` 已执行（Ventus 工具链依赖 `ventus-env`、`ventus-gpgpu*` 等子模块） |

确认镜像就位：

```bash
docker images | grep humber186/ventus
# 期望输出：humber186/ventus   base-latest   <imageid>   ...
```

确认子模块（特别是 `riscv-gnu-toolchain`、`ventus-env`、`ventus-gpgpu*`）状态：

```bash
cd /home/s8/Babel
git submodule status
```

> 当前仓库 `git status` 显示 `riscv-gnu-toolchain` 被删除、`ventus-env` 被新增为子模块 —— 进容器前一定要先 `git submodule update --init --recursive`，否则工具链会缺件。

---

## 2. 一键实例化命令

在宿主机 `/home/s8/Babel` 下执行：

```bash
docker run -it \
  --name babel-ventus \
  --hostname babel-ventus \
  --shm-size=16g \
  --network=host \
  -v /home/s8/Babel:/workspace/Babel:z \
  -v /home/s8/.claude:/workspace/.claude:ro,z \
  -e LOCAL_USER_ID=$(id -u) \
  -e LOCAL_GROUP_ID=$(id -g) \
  -e TERM=${TERM:-xterm-256color} \
  -w /workspace/Babel \
  humber186/ventus:base-latest \
  bash
```

退出容器：`exit` 或 `Ctrl+D`。再次进入：

```bash
docker start -ai babel-ventus
```

---

## 3. 参数逐项说明

### 3.1 `-it … bash`
`-i` 保持 stdin 打开，`-t` 分配伪终端，`bash` 是容器启动命令。如果镜像有自定义 entrypoint 想保留，去掉末尾 `bash` 即可。

### 3.2 `--name babel-ventus`
给容器一个稳定名字，方便后续 `docker start/stop/exec/rm`。一次性使用可以换成 `--rm`，退出即删。

### 3.3 `--hostname babel-ventus`
设置容器内 hostname，多终端打开时不会混淆。

### 3.4 `--shm-size=4g`
默认 `/dev/shm` 只有 64 MB，跑大型仿真/编译（LLVM、Verilator `-threads`、GPGPU 模拟）很容易爆。4 GB 是安全值，跑超大设计可加到 `16g`。

### 3.5 `--network=host`
与宿主共享网络栈：
- 优点：无需 `-p` 端口映射，访问内网镜像源、License 服务、Verdaccio/npm cache 都直通。
- 注意：会暴露宿主机所有本地服务给容器。多用户机器/公用跳板机建议改成 `--network=bridge` + 显式 `-p`。

### 3.6 `-v /home/s8/Babel:/workspace/Babel:z`
**核心挂载**。挂载点 `/workspace/Babel` 是约定路径 ——
- Babel 仓库内的所有相对路径脚本（`scripts/install-eda-toolchain.sh`、`.claude/skills/bb-invoke-*`）都假定工作目录是仓库根。
- 宿主机编辑器、git 操作、Claude Code 仍可继续在 `/home/s8/Babel` 工作，容器内的写入会实时同步过来（bind mount，非 volume）。

挂载是 **双向实时** 的：容器里 `rm -rf` 也会同步删宿主机文件。重要分支先 `git stash`/commit 再进容器。

末尾的 **`:z`** 是 SELinux 标签后缀，**RHEL/CentOS/Rocky/AlmaLinux 等 SELinux enforcing 系统必须加**，否则容器内 `ls` 会报 `Permission denied`（详见 §7.6）。Ubuntu/Debian 默认无 SELinux，加 `:z` 也无副作用，建议统一带上。

### 3.7 `-v /home/s8/.claude:/workspace/.claude:ro`
可选。把 Claude Code 的全局配置（agents、skills、settings）以只读方式挂进去，这样容器内的 Claude Code（若已安装）能复用同一份配置。**只读** 是防止容器内 Claude 误改宿主全局设置。

### 3.8 `-e LOCAL_USER_ID / LOCAL_GROUP_ID`
许多 GPGPU/LLVM 类镜像的 entrypoint 会读这两个变量，自动 `useradd` 一个跟宿主同 UID 的用户，避免容器内写入的文件 owner 变成 root。

如果该镜像 **没有** 这套 UID 注入逻辑（进容器后 `whoami` 是 root、新文件 owner 也是 root），手动补一刀：

```bash
useradd -m -u $(id -u) -g $(id -g) -s /bin/bash me
su - me
cd /workspace/Babel
```

### 3.9 `-e TERM=xterm-256color`
避免容器内 `vim`/`htop`/`tmux` 颜色乱码。

### 3.10 `-w /workspace/Babel`
进入容器后 `pwd` 直接在工程根目录。

### 3.11 GPU 透传（如需）
Ventus 模拟/驱动有时要 OpenCL/CUDA。装了 `nvidia-container-toolkit` 后加：

```bash
--gpus all
```

CPU-only 场景不需要。

---

## 4. 进入容器后的验证清单

```bash
# 1) 挂载点
ls /workspace/Babel/CLAUDE.md
test -f /workspace/Babel/CLAUDE.md && echo "mount OK" || echo "mount FAIL"

# 2) UID 一致性
id                                  # UID 应等于宿主机 $(id -u)
touch /workspace/Babel/.uidtest && rm /workspace/Babel/.uidtest && echo "write OK"

# 3) Ventus 工具链（路径以镜像实际为准，下面是常见位置）
which ventus-gpgpu-isa-sim || ls /opt/ventus-gpgpu-isa-sim
which clang                          # LLVM/Clang
which verilator

# 4) Babel 依赖工具链
source ~/wrk/eda_opensources/eda_env.sh   # 若镜像内已装好则跳过
```

如果 `whoami` 是 root 而 `id` 显示非零 UID，那 entrypoint 没跑 UID 注入；按 §3.8 自己 `useradd`。

---

## 5. 长期使用：封装脚本

把上面那条命令封装成 `scripts/run-ventus.sh`，让团队成员一行调用。建议内容（请按实际镜像 entrypoint 调整）：

```bash
#!/usr/bin/env bash
# scripts/run-ventus.sh — 一键进入挂载了 Babel 的 Ventus 容器
set -euo pipefail

PROJ_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${VENTUS_IMAGE:-humber186/ventus:base-latest}"
CTR_NAME="${VENTUS_CTR_NAME:-babel-ventus}"

if docker ps -a --format '{{.Names}}' | grep -qx "$CTR_NAME"; then
    echo ">> 容器已存在，重启并进入：$CTR_NAME"
    docker start "$CTR_NAME"
    docker exec -it -u "$(id -u):$(id -g)" "$CTR_NAME" bash
else
    docker run -it \
        --name "$CTR_NAME" \
        --hostname "$CTR_NAME" \
        --shm-size=4g \
        --network=host \
        -v "$PROJ_ROOT":/workspace/Babel:z \
        -e LOCAL_USER_ID="$(id -u)" \
        -e LOCAL_GROUP_ID="$(id -g)" \
        -e TERM="${TERM:-xterm-256color}" \
        -w /workspace/Babel \
        "$IMAGE" \
        bash
fi
```

赋权后：`scripts/run-ventus.sh` 即可。

---

## 6. 日常维护

| 操作 | 命令 |
|------|------|
| 查看容器状态 | `docker ps -a \| grep babel-ventus` |
| 查看挂载是否还在 | `docker inspect -f '{{ json .Mounts }}' babel-ventus` |
| 进入正在运行的容器（开第二个 shell） | `docker exec -it -u $(id -u):$(id -g) babel-ventus bash` |
| 拷贝文件出容器 | `docker cp babel-ventus:/workspace/Babel/<path> ./` |
| 查看容器日志 | `docker logs babel-ventus` |
| 停止 | `docker stop babel-ventus` |
| 删除（保留镜像） | `docker rm babel-ventus` |
| 升级镜像后重建 | `docker rm -f babel-ventus && docker pull humber186/ventus:base-latest` |

容器删除 **不影响** 挂载在 `/home/s8/Babel` 的工程文件 —— 它们本来就只属于宿主机。删除容器只会丢容器层（`/tmp`、`apt install` 的额外包、缓存等）。

要把容器内额外装的包持久化，**不要** `docker commit` 长期使用 —— 改成维护一份 Dockerfile `FROM humber186/ventus:base-latest`。

---

## 7. 常见坑

1. **写文件 owner 变 root**
   entrypoint 没做 UID 注入。要么走 §3.8 手动 `useradd`，要么提交 PR 给镜像维护者加 entrypoint。

2. **bind mount 后子模块目录为空**
   子模块在容器里没初始化。容器里跑 `git submodule update --init --recursive` 也可以，但更好是宿主机先跑（避免容器内 git 身份污染）。

3. **`/dev/shm` 太小导致仿真 OOM**
   务必带 `--shm-size=4g`（或更大）。

4. **Claude Code 在容器内运行慢**
   如果不需要在容器内跑 Claude，建议宿主机跑 Claude、容器只跑 EDA/工具链，二者通过 bind mount 共享文件即可。

5. **多用户共用同一容器**
   不要让多人共享同一个 `--name babel-ventus` 容器（UID 冲突）。每人用自己的名字：`--name babel-ventus-$USER`。

6. **`ls /workspace/Babel` 报 `Permission denied`（SELinux 拦截）**

   **症状**：容器内 root 执行 `ls /workspace/Babel` → `cannot open directory '.': Permission denied`，但宿主机上 `ls -ld /home/s8/Babel` 权限正常（`drwxr-xr-x`，owner=s8）。

   **根因**：RHEL/CentOS/Rocky/AlmaLinux 系列 SELinux 默认 `enforcing`，bind-mount 进来的路径仍是 `user_home_t` 标签，容器进程的 SELinux 上下文（`container_t`）无权读 `user_home_t`。这是 MAC（强制访问控制）拦截，跟 uid=0、文件 mode 都无关 —— root 也读不了。

   **诊断**（宿主机执行）：

   ```bash
   getenforce                                      # 期望：Enforcing
   ls -Z /home/s8/Babel | head -2                  # 看 context，大概率是 user_home_t
   sudo ausearch -m avc -ts recent 2>/dev/null | tail -30
   # 输出里出现 "denied { read } ... tcontext=...:user_home_t:..." 即可确认
   ```

   顺带排除 ACL 因素（一般没问题，但 NFS/特殊挂载可能有）：

   ```bash
   ls -ld /home/s8 /home/s8/Babel
   getfacl /home/s8/Babel
   ```

   **修复方案**（按推荐度排序）：

   - **方案 A（推荐，永久）**：给挂载加 SELinux 共享标签 `:z`。Docker 会自动把该路径重打成 `container_file_t`（所有容器可读），并写入策略持久化，重启机器也保留：

     ```bash
     docker rm -f babel-ventus
     # 重新 docker run，挂载参数加 :z（:ro 的挂载写成 ro,z）
     # 见 §2 主命令
     ```

     - `:z`（小写）：共享标签，多容器可共用 —— Babel 工程被多个工具/容器共享，用这个。
     - `:Z`（大写）：私标签，仅当前容器可用 —— 单容器专用临时目录才用。

     > ⚠️ `chcon -Rt container_file_t /home/s8/Babel` 也能临时改，但跑一次 `restorecon` 或系统重启就会被还原。**用 `:z` 才是持久方案。**

   - **方案 B（临时放宽，不推荐长期用）**：把 SELinux 临时切 Permissive。系统层放宽，所有容器都受益，安全性下降。仅在方案 A 不灵又急着干活时用：

     ```bash
     sudo setenforce 0       # 临时切 Permissive
     getenforce               # 期望：Permissive
     # 干完活记得切回：
     sudo setenforce 1
     ```

   - **方案 C（彻底关闭，强烈不建议）**：改 `/etc/selinux/config` 设 `SELINUX=disabled` 后重启整机。失去 SELinux 防护，**别用**。

   **推荐执行顺序**：

     1. `getenforce && sudo ausearch -m avc -ts recent 2>/dev/null | tail -5` 确认根因
     2. `docker rm -f babel-ventus` 删旧容器
     3. 用 §2 带 `:z` 的命令重建容器
     4. 进容器 `ls /workspace/Babel | head` 验证

---

## 8. 与 Babel 流水线的衔接

容器内可以直接跑 Babel 的 EDA 流水线（前提是镜像已带齐 Yosys/OpenSTA/Magic/Netgen/QRouter/KLayout/Verilator，否则按 `.claude/references/tool_versions.md` 安装）：

```bash
cd /workspace/Babel
source ~/wrk/eda_opensources/eda_env.sh     # 若镜像已就绪则跳过

# Claude Code 已在宿主机跑过 PRD/MAS，容器内可继续 RTL→VERIF→SYNTH→PD：
# （实际由 Claude 驱动 .claude/agents/bba-guru-*）
```

Ventus 工具链（GPGPU ISA sim / driver / LLVM）一般用于 Babel 里 GPGPU 类设计（如 `ventus-gpgpu`、`ventus-gpgpu-isa-sim` 子模块）的联合仿真，挂载后这些路径对容器都可见。

---

## 附录 A：完整最小化示例（不读全文版）

```bash
cd /home/s8/Babel
git submodule update --init --recursive
docker run -it --rm \
  --name babel-ventus \
  --shm-size=4g \
  -v /home/s8/Babel:/workspace/Babel:z \
  -e LOCAL_USER_ID=$(id -u) -e LOCAL_GROUP_ID=$(id -g) \
  -w /workspace/Babel \
  humber186/ventus:base-latest bash
```

`--rm` 表示退出即删，适合临时验证。长期工作用 §2 的不带 `--rm` 版本。
