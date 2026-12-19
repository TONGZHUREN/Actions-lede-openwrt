#!/usr/bin/env python3
# ============================================================================
# 自愈补跑：GitHub 的 schedule 在整点高峰会被延迟甚至整批丢弃，
# 所以这里做个兜底 —— 周日北京时间 08:30 ~ 12:00 之间，
# 如果某台机器「今天（北京）还一条运行记录都没有」，就用 workflow_dispatch 补一次。
#
# 幂等：只要今天已经有 run（不管是定时、手动还是上次补的），就跳过，不会重复触发。
# 由 .github/workflows/status-board.yml 每 10 分钟调用一次。
# ============================================================================
import json
import os
import sys
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

REPO = os.environ.get("GITHUB_REPOSITORY", "TONGZHUREN/Actions-lede-openwrt")
TOKEN = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN") or ""
REF = os.environ.get("CATCHUP_REF", "master")
DRY_RUN = (os.environ.get("DRY_RUN", "") or "").strip().lower() in ("1", "true", "yes", "on")
# 手动救急用：跳过「周日 + 08:30-12:00」的时间闸门（幂等判断照旧，不会重复触发）
FORCE = (os.environ.get("CATCHUP_FORCE", "") or "").strip().lower() in ("1", "true", "yes", "on")
API = "https://api.github.com"
BJ = timezone(timedelta(hours=8))

# 补跑窗口（北京时间）：周日 08:30 - 12:00
WIN_START = (8, 30)
WIN_END = (12, 0)

# (显示名, 工作流文件名)
DEVICES = [
    ("极路由 B70", "build-lede.yml"),
    ("斐讯 N1", "build-lede-n1.yml"),
    ("歌华链 GHL-R-001", "build-lede-gehua.yml"),
    ("斐讯 K2P", "build-lede-k2p.yml"),
    ("Cudy TR3000", "build-lede-tr3000.yml"),
    ("斐讯 E1", "build-lede-e1.yml"),
]

HEADERS = {
    "Authorization": "Bearer " + TOKEN,
    "Accept": "application/vnd.github+json",
    "X-GitHub-Api-Version": "2022-11-28",
    "User-Agent": "lede-status-catchup",
}


def api_get(path):
    req = urllib.request.Request(API + path, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.load(resp)


def api_post(path, payload):
    body = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(API + path, data=body, headers=HEADERS, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return resp.status, ""
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read().decode("utf-8", "replace")[:300]


def parse_utc(ts):
    if not ts:
        return None
    try:
        return datetime.strptime(ts, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def main():
    now = datetime.now(BJ)

    if not FORCE:
        if now.weekday() != 6:
            print("今天不是周日（北京），不补跑（要强制补跑就把 CATCHUP_FORCE 设成 1）")
            return 0

        if not (WIN_START <= (now.hour, now.minute) < WIN_END):
            print("不在补跑窗口内（周日 08:30-12:00 北京时间），现在是 %s（要强制补跑就把 CATCHUP_FORCE 设成 1）"
                  % now.strftime("%m-%d %H:%M"))
            return 0
    else:
        print("::warning::CATCHUP_FORCE 已开启，跳过时间闸门检查")

    day_start = now.replace(hour=0, minute=0, second=0, microsecond=0).astimezone(timezone.utc)
    print("补跑检查：北京 %s，今天起点 UTC %s%s"
          % (now.strftime("%Y-%m-%d %H:%M"),
             day_start.strftime("%Y-%m-%d %H:%M"),
             "（试运行，不会真的触发）" if DRY_RUN else ""))

    # 有人正在用「依次编译（按间隔派发）」排队时让路，别插队打乱间隔
    try:
        st = api_get("/repos/%s/actions/workflows/stagger-build.yml/runs?per_page=5" % REPO)
        for run in st.get("workflow_runs") or []:
            if run.get("status") in ("queued", "waiting", "requested", "pending", "in_progress"):
                print("「依次编译」正在派发中（#%s），补跑让路，本次不补"
                      % run.get("run_number", "?"))
                return 0
    except Exception as exc:
        print("（查不到依次编译的状态，忽略：%s）" % exc)

    dispatched, skipped, failed = [], [], []

    for label, wf in DEVICES:
        try:
            data = api_get("/repos/%s/actions/workflows/%s/runs?per_page=20&exclude_pull_requests=true" % (REPO, wf))
        except Exception as exc:
            failed.append("%s（查不到运行记录：%s）" % (label, exc))
            continue

        runs = data.get("workflow_runs") or []
        run_today = None
        active = None
        for run in runs:
            status = run.get("status")
            if status in ("queued", "waiting", "requested", "pending", "in_progress"):
                active = run
                break
            created = parse_utc(run.get("created_at"))
            if created and created >= day_start:
                run_today = run
                break

        if active:
            skipped.append("%s（正在跑：#%s %s）" % (label, active.get("run_number", "?"), active.get("status")))
            continue
        if run_today:
            skipped.append("%s（今天已跑过：#%s %s）"
                           % (label, run_today.get("run_number", "?"), run_today.get("conclusion") or run_today.get("status")))
            continue

        if DRY_RUN:
            dispatched.append("%s（试运行：本来要补跑）" % label)
            continue

        code, err = api_post("/repos/%s/actions/workflows/%s/dispatches" % (REPO, wf), {"ref": REF})
        if code == 204:
            dispatched.append("%s（已补跑）" % label)
        else:
            failed.append("%s（触发失败 HTTP %s：%s）" % (label, code, err))

    for line in skipped:
        print("跳过 " + line)
    for line in dispatched:
        print("补跑 " + line)
    for line in failed:
        print("::warning::" + line)

    print("合计：补跑 %d 台，跳过 %d 台，失败 %d 台" % (len(dispatched), len(skipped), len(failed)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
