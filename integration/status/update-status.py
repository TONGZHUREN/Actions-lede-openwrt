#!/usr/bin/env python3
# ============================================================================
# 编译进度看板：读六套构建工作流的最近一次运行，生成 README 里的状态表格
#   灰 ⚪ 还没开始 / 从没跑过
#   黄 🟡 排队中、编译中（带真实百分比：已完成步骤 / 总步骤）
#   绿 🟢 成功
#   红 🔴 失败（cancelled / timed_out 也按失败显示）
# 由 .github/workflows/status-board.yml 定时调用，只替换 README 里
# <!-- STATUS:START --> 与 <!-- STATUS:END --> 之间的内容，其它一个字都不动。
# ============================================================================
import json
import os
import sys
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

REPO = os.environ.get("GITHUB_REPOSITORY", "TONGZHUREN/Actions-lede-openwrt")
TOKEN = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN") or ""
README = "README.md"
API = "https://api.github.com"
BJ = timezone(timedelta(hours=8))

# (看板显示名, 工作流文件名)
DEVICES = [
    ("极路由 B70", "build-lede.yml"),
    ("斐讯 N1", "build-lede-n1.yml"),
    ("歌华链 GHL-R-001", "build-lede-gehua.yml"),
    ("斐讯 K2P", "build-lede-k2p.yml"),
    ("Cudy TR3000", "build-lede-tr3000.yml"),
    ("斐讯 E1", "build-lede-e1.yml"),
]

START = "<!-- STATUS:START -->"
END = "<!-- STATUS:END -->"


def api(path):
    req = urllib.request.Request(
        API + path,
        headers={
            "Authorization": "Bearer " + TOKEN,
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "lede-status-board",
        },
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.load(resp)


def to_bj(ts):
    if not ts:
        return None
    try:
        return datetime.strptime(ts, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).astimezone(BJ)
    except ValueError:
        return None


def bar(pct):
    filled = max(0, min(10, int(pct // 10)))
    return "█" * filled + "░" * (10 - filled)


def percent_from_steps(run_id):
    """真实进度：把已经开始执行的 job 的步骤算完成比例（还没开始的 job 不算，免得被拉低）"""
    try:
        jobs = api("/repos/%s/actions/runs/%s/jobs?per_page=100" % (REPO, run_id)).get("jobs", [])
    except Exception:
        return None
    total = done = 0
    for job in jobs:
        if job.get("status") == "queued":
            continue
        for step in job.get("steps") or []:
            total += 1
            if step.get("status") == "completed":
                done += 1
    if total == 0:
        return None
    return int(round(done * 100.0 / total))


def describe(label, wf_file):
    try:
        data = api("/repos/%s/actions/workflows/%s/runs?per_page=1&exclude_pull_requests=true" % (REPO, wf_file))
    except Exception as exc:  # 网络/限流/权限问题都不该让看板整体挂掉
        return "| %s | ⚪ 未知 | `░░░░░░░░░░` — | — | — |" % label, "unknown", exc

    runs = data.get("workflow_runs") or []
    if not runs:
        return "| %s | ⚪ 还没跑过 | `░░░░░░░░░░` 0%% | — | — |" % label, "idle", None

    run = runs[0]
    status = run.get("status")
    conclusion = run.get("conclusion")
    url = run.get("html_url", "")
    started = to_bj(run.get("run_started_at") or run.get("created_at"))
    when = started.strftime("%m-%d %H:%M") if started else "—"

    if status in ("queued", "waiting", "requested", "pending"):
        state, pct = "🟡 排队中", 0
    elif status == "in_progress":
        pct = percent_from_steps(run.get("id"))
        state = "🟡 编译中"
        if pct is None:
            pct = 0
    elif status == "completed":
        pct = 100
        if conclusion == "success":
            state = "🟢 成功"
        elif conclusion == "cancelled":
            state = "🔴 已取消"
        elif conclusion in ("timed_out", "failure", "startup_failure"):
            state = "🔴 失败"
        else:
            state = "🔴 " + str(conclusion)
    else:
        state, pct = "🟡 " + str(status), 0

    # 耗时
    if status == "completed":
        done_at = to_bj(run.get("updated_at"))
        if started and done_at:
            mins = max(0, int((done_at - started).total_seconds() // 60))
            dur = "%d 分钟" % mins
        else:
            dur = "—"
    else:
        if started:
            mins = max(0, int((datetime.now(BJ) - started).total_seconds() // 60))
            dur = "已跑 %d 分钟" % mins
        else:
            dur = "—"

    pct_txt = "%d%%" % pct
    row = "| [%s](%s) | %s | `%s` %s | %s | %s |" % (
        label,
        url,
        state,
        bar(pct),
        pct_txt,
        when,
        dur,
    )
    return row, status, None


def build_block():
    rows = []
    running = 0
    for label, wf in DEVICES:
        row, status, _err = describe(label, wf)
        rows.append(row)
        if status == "in_progress":
            running += 1

    now = datetime.now(BJ).strftime("%Y-%m-%d %H:%M")
    head = [
        START,
        "### 编译进度看板",
        "",
        "> 自动刷新，每 10 分钟一次（最近更新 **%s** 北京时间）。"
        "🟢 成功　🔴 失败／取消　🟡 编译中／排队　⚪ 还没开始" % now,
        "> 百分比 = 本次运行里**已完成的构建步骤 ÷ 总步骤**，编译过程中会实时往上走；点机型名直达那次运行的日志。",
        "",
        "| 设备 | 状态 | 进度 | 最近一次 | 耗时 |",
        "|---|---|---|---|---|",
    ]
    tail = ["", END]
    return "\n".join(head + rows + tail), running


def main():
    with open(README, "r", encoding="utf-8") as fh:
        text = fh.read()

    if START not in text or END not in text:
        print("README 里没有 STATUS 标记，跳过（请先放 <!-- STATUS:START --> / <!-- STATUS:END -->）")
        return 0

    block, running = build_block()
    pre, rest = text.split(START, 1)
    _old, post = rest.split(END, 1)
    new_text = pre + block + post

    if new_text == text:
        print("看板内容没变化，不提交")
        return 0

    with open(README, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(new_text)
    print("看板已更新（正在编译 %d 台）" % running)
    return 0


if __name__ == "__main__":
    sys.exit(main())
