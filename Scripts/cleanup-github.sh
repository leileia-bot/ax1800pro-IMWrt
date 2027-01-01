#!/usr/bin/env bash
# 发一版清一版：每个变体只保留最新一条 Release 和对应 Tag，保留 -latest 浮动 Tag；
# 当前工作流的运行记录只保留本次，更早的自动清理。
set -euo pipefail

: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY 未设置}"
: "${GITHUB_RUN_ID:?GITHUB_RUN_ID 未设置}"
API="repos/${GITHUB_REPOSITORY}"
WORKFLOW_FILE="${GITHUB_WORKFLOW_REF#*/.github/workflows/}"
WORKFLOW_FILE="${WORKFLOW_FILE%%@*}"
RUNS_API="${API}/actions/workflows/${WORKFLOW_FILE}/runs"
VARIANTS=(ax1800pro-wifi-yes ax1800pro-wifi-no)

log() { echo "[cleanup] $*"; }

retry() {
	local n=1
	while [ "$n" -le 3 ]; do
		if "$@" >/dev/null 2>&1; then return 0; fi
		sleep 2
		n=$((n + 1))
	done
	return 1
}

is_allowed_release() {
	local tag="$1" keep
	for keep in "${KEEP_RELEASE_TAGS[@]:-}"; do
		[ -n "$keep" ] && [ "$tag" = "$keep" ] && return 0
	done
	return 1
}

is_allowed_tag() {
	local tag="$1" keep
	for keep in "${ALLOWED_TAGS[@]:-}"; do
		[ -n "$keep" ] && [ "$tag" = "$keep" ] && return 0
	done
	return 1
}

# 1) 找出每个变体最新的时间戳 Release；按 YYYYMMDD-HHMMSS 后缀倒序取第一条。
KEEP_RELEASE_TAGS=()
for prefix in "${VARIANTS[@]}"; do
	tag="$(gh api --paginate "${API}/releases?per_page=100" \
		--jq ".[] | select(.tag_name | startswith(\"${prefix}-\")) | select((.tag_name | endswith(\"-latest\")) | not) | .tag_name" \
		2>/dev/null | sort -r | head -1 || true)"
	if [ -n "$tag" ]; then
		KEEP_RELEASE_TAGS+=("$tag")
		log "保留最新 Release: ${tag}"
	fi
done

while IFS= read -r tag; do
	[ -n "$tag" ] || continue
	is_allowed_release "$tag" && continue
	log "删除旧 Release: ${tag}"
	if ! retry gh release delete "$tag" --repo "$GITHUB_REPOSITORY" --yes --cleanup-tag; then
		log "WARN: 删除 Release 失败: ${tag}"
	fi
done < <(gh api --paginate "${API}/releases?per_page=100" --jq '.[].tag_name // empty' 2>/dev/null || true)

# 2) Tags：只保留各变体最新 Release tag 与 -latest 浮动标签。
ALLOWED_TAGS=("${KEEP_RELEASE_TAGS[@]:-}")
for prefix in "${VARIANTS[@]}"; do
	ALLOWED_TAGS+=("${prefix}-latest")
done

while IFS= read -r tag; do
	[ -n "$tag" ] || continue
	is_allowed_tag "$tag" && continue
	enc="$(printf '%s' "$tag" | jq -sRr @uri)"
	log "删除旧 Tag: ${tag}"
	if ! retry gh api -X DELETE "${API}/git/refs/tags/${enc}"; then
		log "WARN: 删除 Tag 失败: ${tag}"
	fi
done < <(gh api --paginate "${API}/tags?per_page=100" --jq '.[].name // empty' 2>/dev/null || true)

# 3) 工作流运行记录：仅保留当前工作流的本次运行，删除该工作流更早的运行。
while IFS=' ' read -r rid status; do
	[ -n "${rid:-}" ] || continue
	[ "$rid" -lt "$GITHUB_RUN_ID" ] || continue
	if [ "${status:-}" != "completed" ]; then
		log "取消旧工作流运行: ${rid} (${status:-unknown})"
		gh api -X POST "${API}/actions/runs/${rid}/cancel" >/dev/null 2>&1 || true
		for _ in $(seq 1 30); do
			st="$(gh api "${API}/actions/runs/${rid}" --jq '.status // empty' 2>/dev/null || true)"
			[ "$st" = "completed" ] && break
			sleep 2
		done
	fi
	log "删除旧工作流运行: ${rid}"
	ok=0
	for _ in $(seq 1 6); do
		if gh api -X DELETE "${API}/actions/runs/${rid}" >/dev/null 2>&1; then
			ok=1
			break
		fi
		sleep 3
	done
	[ "$ok" = 1 ] || log "WARN: 删除工作流运行失败: ${rid}"
done < <(gh api --paginate "${RUNS_API}?per_page=100" --jq '.workflow_runs[] | "\(.id) \(.status)"' 2>/dev/null || true)

# 4) 终检：Release 每变体最多 1 条、Tag 仅允许保留项、当前工作流无更早运行。
sleep 2
REL_COUNT="$(gh api --paginate "${API}/releases?per_page=100" --jq '.[].id' 2>/dev/null | grep -c . || true)"
TAG_COUNT="$(gh api --paginate "${API}/tags?per_page=100" --jq '.[].name' 2>/dev/null | grep -c . || true)"
REL_COUNT="${REL_COUNT:-0}"; TAG_COUNT="${TAG_COUNT:-0}"
OLD_RUN="$(gh api --paginate "${RUNS_API}?per_page=100" --jq ".workflow_runs[] | select(.id < ${GITHUB_RUN_ID}) | .id" 2>/dev/null | head -1 || true)"
log "清理完成：releases=${REL_COUNT} tags=${TAG_COUNT} older_runs=${OLD_RUN:-none}"
[ "$REL_COUNT" -le 2 ] || { log "ERROR: 仍有多个 Release"; exit 1; }
[ "$TAG_COUNT" -le 4 ] || { log "ERROR: 仍有多个 Tag"; exit 1; }
[ -z "$OLD_RUN" ] || { log "ERROR: 仍有旧工作流运行: ${OLD_RUN}"; exit 1; }