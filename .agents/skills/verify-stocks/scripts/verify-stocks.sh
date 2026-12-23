#!/bin/bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}"

usage() {
  cat >&2 <<'EOF'
Usage:
  verify-stocks.sh doctor
  verify-stocks.sh validate
  verify-stocks.sh bar-look [--set prop=val]... [--out file.png]
  verify-stocks.sh drive <scenario> [--proof-dir <dir>] [--seed <stocks.json>]
  verify-stocks.sh cleanup

Scenarios:
  cold-start, bar-modes, popup-ranges, edit-reorder, ticker-search, custom-preserve
EOF
}

cmd_doctor() {
  local failed=0
  local check_ok=0

  ok() { printf 'OK   %s\n' "$1"; }
  fail() { printf 'FAIL %s\n' "$1"; failed=1; }

  local branch sha
  branch="$(git -C "$REPO_ROOT" branch --show-current 2>/dev/null || echo "detached")"
  sha="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo "unknown")"
  printf 'INFO repo=%s branch=%s sha=%s\n' "$REPO_ROOT" "${branch:-detached}" "$sha"

  local f
  for f in manifest.json BarWidget.qml Model.js Sparkline.qml test.js i18n/en.json; do
    if [[ -f "$REPO_ROOT/$f" ]]; then
      ok "repo file: $f"
    else
      fail "missing repo file: $f"
    fi
  done

  local tool
  for tool in node curl jq quickshell magick omarchy hyprctl; do
    if command -v "$tool" >/dev/null 2>&1; then
      ok "tool: $tool ($(command -v "$tool"))"
    else
      fail "missing tool: $tool"
    fi
  done

  for f in "$OMARCHY_PATH/shell/Ui/PopupCard.qml" "$OMARCHY_PATH/shell/Ui/PluginBarApi.qml"; do
    if [[ -f "$f" ]]; then
      ok "omarchy ui: $f"
    else
      fail "missing omarchy ui: $f"
    fi
  done

  if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    local monitors_json
    if monitors_json="$(hyprctl monitors -j 2>/dev/null)" && jq -e 'any(.[]; .dpmsStatus)' >/dev/null 2>&1 <<<"$monitors_json"; then
      ok "hyprland dpms: active display detected"
    else
      fail "hyprland dpms: no active DPMS display (PopupCard requires on-screen rendering)"
    fi
  else
    fail "hyprland dpms: cannot check without hyprctl and jq"
  fi

  if command -v curl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    local spark_resp
    if spark_resp="$(curl -fsS --max-time 6 -A "Mozilla/5.0" "https://query1.finance.yahoo.com/v7/finance/spark?symbols=NVDA&range=1d&interval=5m" 2>/dev/null)" \
      && jq -e '.spark.result[0].symbol == "NVDA"' >/dev/null 2>&1 <<<"$spark_resp"; then
      check_ok=1
      ok "yahoo finance: /v7/finance/spark reachable"
    else
      fail "yahoo finance: /v7/finance/spark unreachable or unexpected response"
    fi
  fi

  local _=$check_ok
  return "$failed"
}

cmd_validate() {
  local rc=0
  printf '==> node test.js\n'
  if ! node "$REPO_ROOT/test.js"; then
    rc=1
  fi
  printf '==> omarchy plugin validate\n'
  if ! omarchy plugin validate "$REPO_ROOT"; then
    rc=1
  fi
  return "$rc"
}

cmd_bar_look() {
  exec omarchy agent look plugin "$REPO_ROOT" "$@"
}

cmd_cleanup() {
  pgrep -f -- "^(/usr/bin/)?quickshell -p /tmp/stocks-verify-work-" | xargs -r kill 2>/dev/null || true
  rm -rf /tmp/stocks-verify-work-*
  printf 'Cleaned up /tmp/stocks-verify-work-* (proof dirs untouched)\n'
}

file_sha_or_missing() {
  local p="$1"
  if [[ -f "$p" ]]; then
    sha256sum "$p" | awk '{print $1}'
  else
    printf 'missing'
  fi
}

cmd_drive() {
  local scenario="${1:-}"
  if [[ -z $scenario ]]; then
    usage
    return 2
  fi
  shift

  case "$scenario" in
    cold-start|bar-modes|popup-ranges|edit-reorder|ticker-search|custom-preserve) ;;
    *)
      printf 'Unknown scenario: %s\n' "$scenario" >&2
      usage
      return 2
      ;;
  esac

  local proof_dir=""
  local seed_file=""
  while (( $# )); do
    case "$1" in
      --proof-dir)
        proof_dir="${2:?--proof-dir needs a path}"
        shift 2
        ;;
      --seed)
        seed_file="${2:?--seed needs a path}"
        shift 2
        ;;
      *)
        printf 'Unknown option: %s\n' "$1" >&2
        usage
        return 2
        ;;
    esac
  done

  if [[ -n $seed_file && ! -f $seed_file ]]; then
    printf 'Seed file not found: %s\n' "$seed_file" >&2
    return 2
  fi

  local run_id
  run_id="$(date +%Y%m%d-%H%M%S)-$$"
  local work="/tmp/stocks-verify-work-${run_id}"
  if [[ -z $proof_dir ]]; then
    proof_dir="/tmp/stocks-verify-proof-${scenario}-${run_id}"
  fi

  # Check DPMS before launching PopupCard scene.
  if ! hyprctl monitors -j 2>/dev/null | jq -e 'any(.[]; .dpmsStatus)' >/dev/null 2>&1; then
    printf 'FAIL display DPMS is off; PopupCard cannot render offscreen. Do not force DPMS on.\n' >&2
    return 1
  fi

  local real_home="$HOME"
  local real_state_path="${real_home}/.local/state/omarchy/settings/stocks.json"
  local real_state_before
  real_state_before="$(file_sha_or_missing "$real_state_path")"

  mkdir -p "$proof_dir"
  mkdir -p "$work/config" "$work/home/.local/state/omarchy/settings" "$work/home/.config" "$work/home/.cache"

  cleanup_work() {
    if [[ -n ${work:-} && -d $work ]]; then
      pgrep -f -- "^(/usr/bin/)?quickshell -p ${work}/config" | xargs -r kill 2>/dev/null || true
      rm -rf "$work"
    fi
  }
  trap cleanup_work EXIT

  if [[ -d "${real_home}/.config/omarchy" ]]; then
    ln -s "${real_home}/.config/omarchy" "$work/home/.config/omarchy"
  fi
  if [[ -d "${real_home}/.local/share" ]]; then
    ln -s "${real_home}/.local/share" "$work/home/.local/share"
  fi
  if [[ -d "${real_home}/.local/state/omarchy/current" ]]; then
    mkdir -p "$work/home/.local/state/omarchy"
    ln -s "${real_home}/.local/state/omarchy/current" "$work/home/.local/state/omarchy/current"
  fi

  local iso_state_path="$work/home/.local/state/omarchy/settings/stocks.json"
  if [[ -n $seed_file ]]; then
    cp "$seed_file" "$iso_state_path"
  elif [[ $scenario == "custom-preserve" ]]; then
    cat > "$iso_state_path" <<'JSON'
{
  "symbols": [
    { "symbol": "^IXIC", "name": "Nasdaq", "shortLabel": "NDX", "pinned": true },
    { "symbol": "NVDA", "name": "NVDA", "shortLabel": "NVDA", "pinned": true }
  ],
  "activeSymbol": "NVDA",
  "range": "1d",
  "barMode": "full"
}
JSON
  fi

  local item
  for item in "$OMARCHY_PATH"/shell/*; do
    [[ $(basename "$item") == "shell.qml" ]] || ln -s "$item" "$work/config/$(basename "$item")"
  done

  local component_url proof_dir_json scenario_json expected_state_prefix_json
  component_url="$(jq -Rn --arg path "$REPO_ROOT/BarWidget.qml" '"file://" + ($path | split("/") | map(@uri) | join("/"))')"
  proof_dir_json="$(jq -Rn --arg path "$proof_dir" '$path')"
  scenario_json="$(jq -Rn --arg s "$scenario" '$s')"
  expected_state_prefix_json="$(jq -Rn --arg p "$work/home/" '$p')"

  cat > "$work/config/shell.qml" <<EOF
import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

ShellRoot {
  id: root
  property var widget: null
  property var popupCard: null
  property string scenario: $scenario_json
  property string proofDir: $proof_dir_json
  property string expectedStatePrefix: $expected_state_prefix_json
  property int ticks: 0
  property int phase: 0
  property int settleTicks: 0
  property bool busy: false
  property bool done: false
  property real prevFetchMs: 0
  property string swapSym0: ""
  property string swapSym1: ""
  property var assertions: ({})
  property var notes: []

  PluginBarApi {
    id: barApi
    pluginId: "virasak.stocks"
    moduleName: "virasak.stocks"
    foreground: Commons.Color.popups.text
    barForeground: Commons.Color.popups.text
    background: (Commons.Color.bar && Commons.Color.bar.background) ? Commons.Color.bar.background : "#16161e"
    urgent: Commons.Color.urgent
    fontFamily: Style.font.family
    position: "top"
    vertical: false
    barSize: Style.bar.sizeHorizontal
    _requestPopout: function(owner) { barApi.activePopout = owner }
    _releasePopout: function(owner) { if (barApi.activePopout === owner) barApi.activePopout = null }
    _showTooltip: function(target, text) {}
    _hideTooltip: function(target) {}
    _registerClickTarget: function(target) {}
    _unregisterClickTarget: function(target) {}
    _notePopoutCard: function(card) {}
    _popoutCardFor: function(owner) { return null }
    _switchPanelFrom: function(owner, direction) { return false }
    _targetBelongsToWindow: function(target, window) {
      return !!(target && window && target.QsWindow && target.QsWindow.window === window)
    }
    _moduleWidgets: function(id) {
      return (id === "virasak.stocks" && root.widget) ? [root.widget] : []
    }
    _run: function(command) {}
  }

  FloatingWindow {
    id: win
    implicitWidth: 760
    implicitHeight: Style.bar.sizeHorizontal + 20
    color: Commons.Color.background

    Rectangle {
      id: frame
      anchors.centerIn: parent
      width: root.widget ? Math.min(740, Math.max(160, root.widget.width + 48)) : 700
      height: Style.bar.sizeHorizontal + 8
      color: (Commons.Color.bar && Commons.Color.bar.background) ? Commons.Color.bar.background : "#16161e"

      Item {
        id: host
        anchors.centerIn: parent
        width: frame.width - 16
        height: Style.bar.sizeHorizontal
      }
    }
  }

  function findPopupCard(w) {
    if (!w) return null
    var pools = [w.data, w.resources]
    for (var p = 0; p < pools.length; p++) {
      var pool = pools[p]
      if (!pool || typeof pool.length !== "number") continue
      for (var i = 0; i < pool.length; i++) {
        var child = pool[i]
        if (child && typeof child.fittedContentWidth === "function") return child
      }
    }
    return null
  }

  function findPopupGrabTarget(pc) {
    if (!pc) return null
    var ci = pc.contentItem
    if (ci && typeof ci.grabToImage === "function") return ci
    if (ci && typeof ci.length === "number" && ci.length > 0) {
      var first = ci[0]
      if (first && first.parent && first.parent.parent && typeof first.parent.parent.grabToImage === "function") {
        return first.parent.parent
      }
      if (first && typeof first.grabToImage === "function") return first
    }
    return null
  }

  function findSearchField(node, seen) {
    if (!node) return null
    if (!seen) seen = []
    for (var s = 0; s < seen.length; s++) {
      if (seen[s] === node) return null
    }
    seen.push(node)
    if (("placeholderText" in node) && ("text" in node)) return node
    var lists = [node.children, node.data]
    for (var l = 0; l < lists.length; l++) {
      var arr = lists[l]
      if (!arr || typeof arr.length !== "number") continue
      for (var i = 0; i < arr.length; i++) {
        var found = findSearchField(arr[i], seen)
        if (found) return found
      }
    }
    return null
  }

  function findByObjectName(node, name, seen) {
    if (!node) return null
    if (!seen) seen = []
    for (var s = 0; s < seen.length; s++) {
      if (seen[s] === node) return null
    }
    seen.push(node)
    if (node.objectName === name) return node
    var lists = [node.children, node.data]
    for (var l = 0; l < lists.length; l++) {
      var arr = lists[l]
      if (!arr || typeof arr.length !== "number") continue
      for (var i = 0; i < arr.length; i++) {
        var found = findByObjectName(arr[i], name, seen)
        if (found) return found
      }
    }
    return null
  }

  function checkSourceLinkVisibleAndUnclipped() {
    var popupRoot = (root.popupCard && root.popupCard.contentItem && root.popupCard.contentItem.length > 0)
      ? root.popupCard.contentItem[0]
      : root.popupCard
    var srcLink = findByObjectName(popupRoot, "sourceLink", [])
    if (!srcLink || !srcLink.visible || srcLink.width <= 0 || srcLink.height <= 0) return false
    var holder = popupRoot ? popupRoot.parent : null
    if (!holder || holder.height <= 0) return true
    var bottomY = srcLink.mapToItem(holder, 0, srcLink.height).y
    return bottomY <= holder.height + 1
  }

  function findSymbolItem(sym) {
    if (!root.widget || !root.widget.symbols) return null
    for (var i = 0; i < root.widget.symbols.length; i++) {
      if (root.widget.symbols[i].symbol === sym) return root.widget.symbols[i]
    }
    return null
  }

  function stateObj() {
    var w = root.widget
    var syms = []
    if (w && w.symbols) {
      for (var i = 0; i < w.symbols.length; i++) {
        syms.push({
          symbol: w.symbols[i].symbol,
          name: w.symbols[i].name,
          shortLabel: w.symbols[i].shortLabel,
          pinned: w.symbols[i].pinned
        })
      }
    }
    var searchSyms = []
    if (w && w.searchResults) {
      for (var j = 0; j < w.searchResults.length; j++) {
        searchSyms.push(w.searchResults[j].symbol)
      }
    }
    return {
      scenario: root.scenario,
      stateFilePath: w ? w.stateFilePath : "",
      quotesCount: w && w.quotes ? Object.keys(w.quotes).length : 0,
      symbols: syms,
      activeSymbol: w ? w.activeSymbol : "",
      range: w ? w.range : "",
      barMode: w ? w.barMode : "",
      barText: w ? w.barText : "",
      tooltipString: w ? w.tooltipString : "",
      popupOpen: w ? w.popupOpen : false,
      popupMode: w ? w.popupMode : "",
      searchResultsCount: w && w.searchResults ? w.searchResults.length : 0,
      searchResultSymbols: searchSyms,
      fetchFailed: w ? w.fetchFailed : false,
      assertions: root.assertions,
      notes: root.notes
    }
  }

  function grabItem(item, filename, next) {
    if (!item || typeof item.grabToImage !== "function") {
      root.notes.push("grab skipped (no item) for " + filename)
      if (next) next()
      return
    }
    root.busy = true
    var outPath = root.proofDir + "/" + filename
    var started = item.grabToImage(function(result) {
      if (result) {
        var ok = result.saveToFile(outPath)
        if (!ok) console.log("VERIFY_ERROR saveToFile failed for " + outPath)
      } else {
        console.log("VERIFY_ERROR grabToImage returned null for " + filename)
      }
      root.busy = false
      if (next) next()
    })
    if (!started) {
      root.notes.push("grabToImage did not start for " + filename)
      root.busy = false
      if (next) next()
    }
  }

  function grabPopup(filename, next) {
    if (!root.widget || !root.widget.popupOpen) {
      root.notes.push("popup closed before grab " + filename)
      if (next) next()
      return
    }
    var target = findPopupGrabTarget(root.popupCard)
    if (!target) {
      root.notes.push("popup grab target missing for " + filename)
      if (next) next()
      return
    }
    grabItem(target, filename, next)
  }

  function finish() {
    if (root.done) return
    root.done = true
    console.log("VERIFY_STATE " + JSON.stringify(stateObj()))
    console.log("VERIFY_DONE")
    Qt.quit()
  }

  function failNow(msg) {
    if (root.done) return
    root.done = true
    console.log("VERIFY_ERROR " + msg)
    if (root.widget) console.log("VERIFY_STATE " + JSON.stringify(stateObj()))
    Qt.quit()
  }

  Timer {
    interval: 250
    repeat: true
    running: true
    onTriggered: {
      if (root.done || root.busy) return
      root.ticks++
      if (root.ticks > 64) {
        failNow("timeout after 16s in scenario=" + root.scenario + " phase=" + root.phase)
        return
      }

      if (root.phase === 0) {
        var component = Qt.createComponent($component_url)
        if (component.status !== Component.Ready) {
          failNow("component error: " + component.errorString())
          return
        }
        root.widget = component.createObject(host, {
          bar: barApi,
          moduleName: "virasak.stocks",
          height: Style.bar.sizeHorizontal
        })
        if (!root.widget) {
          failNow("createObject failed: " + component.errorString())
          return
        }
        root.widget.anchors.verticalCenter = host.verticalCenter
        root.widget.anchors.right = host.right
        root.popupCard = findPopupCard(root.widget)
        root.assertions["stateIsolated"] = String(root.widget.stateFilePath || "").indexOf(root.expectedStatePrefix) === 0
        if (!root.assertions["stateIsolated"]) {
          failNow("stateFilePath not isolated: " + root.widget.stateFilePath)
          return
        }
        root.assertions["popupCardFound"] = root.popupCard !== null
        root.phase = 1
        return
      }

      var w = root.widget
      if (root.phase === 1) {
        var readyQuotes = !w.loading && Object.keys(w.quotes).length > 0 && w.lastFetchMs > 0
        if (!readyQuotes) return
        if (root.scenario === "custom-preserve" && w.symbols.length !== 2) return
        root.settleTicks++
        if (root.settleTicks < 3) return
        root.settleTicks = 0
        root.assertions["initialQuotesLoaded"] = Object.keys(w.quotes).length > 0
        root.phase = 2
      }

      if (root.scenario === "cold-start") {
        if (root.phase === 2) {
          var nvda = findSymbolItem("NVDA")
          root.assertions["hydratedNVDA"] = !!(nvda && nvda.name && nvda.name !== "NVDA")
          root.phase = 3
          grabItem(frame, "bar.png", function() {
            w.popupOpen = true
          })
        } else if (root.phase === 3) {
          root.settleTicks++
          if (root.settleTicks < 2) return
          root.assertions["sourceLinkVisible"] = checkSourceLinkVisibleAndUnclipped()
          root.assertions["sourceUrlValid"] = (w.sourceUrl === "https://finance.yahoo.com" && typeof w.openSource === "function")
          root.phase = 4
          grabPopup("popup.png", finish)
        }
      } else if (root.scenario === "bar-modes") {
        if (root.phase === 2) {
          root.assertions["initialFull"] = w.barMode === "full"
          root.phase = 3
          grabItem(frame, "bar-full.png", function() {
            w.cycleBarMode()
            root.assertions["cycledCompact"] = w.barMode === "compact"
          })
        } else if (root.phase === 3) {
          root.phase = 4
          grabItem(frame, "bar-compact.png", function() {
            w.cycleBarMode()
            root.assertions["cycledPrice"] = w.barMode === "price"
          })
        } else if (root.phase === 4) {
          root.phase = 5
          grabItem(frame, "bar-price.png", function() {
            w.cycleBarMode()
            root.assertions["cycledBackFull"] = w.barMode === "full"
          })
        } else if (root.phase === 5) {
          root.phase = 6
          grabItem(frame, "bar.png", finish)
        }
      } else if (root.scenario === "popup-ranges") {
        if (root.phase === 2) {
          w.popupOpen = true
          root.settleTicks = 0
          root.phase = 3
        } else if (root.phase === 3) {
          root.settleTicks++
          if (root.settleTicks < 2) return
          root.settleTicks = 0
          root.phase = 4
          grabPopup("popup-1d.png", function() {
            root.prevFetchMs = w.lastFetchMs
            w.setRange("5d")
          })
        } else if (root.phase === 4) {
          if (w.loading || w.range !== "5d" || w.lastFetchMs <= root.prevFetchMs) return
          root.settleTicks++
          if (root.settleTicks < 2) return
          root.settleTicks = 0
          root.assertions["range5dLoaded"] = true
          root.phase = 5
          grabPopup("popup-5d.png", function() {
            root.prevFetchMs = w.lastFetchMs
            w.setRange("1mo")
          })
        } else if (root.phase === 5) {
          if (w.loading || w.range !== "1mo" || w.lastFetchMs <= root.prevFetchMs) return
          root.settleTicks++
          if (root.settleTicks < 2) return
          root.settleTicks = 0
          root.assertions["range1moLoaded"] = true
          root.phase = 6
          grabPopup("popup-1mo.png", function() {
            grabItem(frame, "bar.png", finish)
          })
        }
      } else if (root.scenario === "edit-reorder") {
        if (root.phase === 2) {
          w.popupOpen = true
          root.settleTicks = 0
          root.phase = 3
        } else if (root.phase === 3) {
          root.settleTicks++
          if (root.settleTicks < 2) return
          w.enterEditMode()
          root.assertions["inEditMode"] = w.popupMode === "edit"
          root.settleTicks = 0
          root.phase = 4
        } else if (root.phase === 4) {
          root.settleTicks++
          if (root.settleTicks < 1) return
          root.swapSym0 = w.symbols.length > 0 ? w.symbols[0].symbol : ""
          root.swapSym1 = w.symbols.length > 1 ? w.symbols[1].symbol : ""
          root.assertions["sourceLinkVisible"] = checkSourceLinkVisibleAndUnclipped()
          root.phase = 5
          grabPopup("popup-edit.png", function() {
            w.moveTicker(0, 1)
            root.assertions["reorderedFirstTwo"] =
              w.symbols.length > 1 &&
              w.symbols[0].symbol === root.swapSym1 &&
              w.symbols[1].symbol === root.swapSym0
          })
        } else if (root.phase === 5) {
          root.settleTicks++
          if (root.settleTicks < 3) return
          root.phase = 6
          grabPopup("popup.png", function() {
            grabItem(frame, "bar.png", finish)
          })
        }
      } else if (root.scenario === "ticker-search") {
        if (root.phase === 2) {
          w.popupOpen = true
          root.settleTicks = 0
          root.phase = 3
        } else if (root.phase === 3) {
          root.settleTicks++
          if (root.settleTicks < 2) return
          w.startAdding()
          root.assertions["inAddMode"] = w.popupMode === "add"
          root.settleTicks = 0
          root.phase = 4
        } else if (root.phase === 4) {
          root.settleTicks++
          if (root.settleTicks < 1) return
          var searchRoot = (root.popupCard && root.popupCard.contentItem && root.popupCard.contentItem.length > 0)
            ? root.popupCard.contentItem[0]
            : root.popupCard
          var field = findSearchField(searchRoot, [])
          root.assertions["searchFieldFound"] = field !== null
          if (!field) {
            failNow("search TextField not found")
            return
          }
          field.text = "AMZN"
          w.runSearch()
          root.settleTicks = 0
          root.phase = 5
        } else if (root.phase === 5) {
          if (!w.searchResults || w.searchResults.length === 0) return
          root.settleTicks++
          if (root.settleTicks < 2) return
          root.assertions["searchResultsPresent"] = w.searchResults.length > 0
          root.assertions["sourceLinkVisible"] = checkSourceLinkVisibleAndUnclipped()
          root.phase = 6
          grabPopup("popup.png", function() {
            grabItem(frame, "bar.png", finish)
          })
        }
      } else if (root.scenario === "custom-preserve") {
        if (root.phase === 2) {
          var ixic = findSymbolItem("^IXIC")
          var nvdaItem = findSymbolItem("NVDA")
          root.assertions["customNamePreserved"] = !!(ixic && ixic.name === "Nasdaq")
          root.assertions["customShortLabelPreserved"] = !!(ixic && ixic.shortLabel === "NDX")
          root.assertions["defaultHydratedNVDA"] = !!(nvdaItem && nvdaItem.name && nvdaItem.name !== "NVDA")
          root.phase = 3
          grabItem(frame, "bar.png", function() {
            w.popupOpen = true
          })
        } else if (root.phase === 3) {
          root.settleTicks++
          if (root.settleTicks < 2) return
          root.phase = 4
          grabPopup("popup.png", finish)
        }
      }
    }
  }
}
EOF

  local launch_cmd
  launch_cmd="export HOME=${work@Q}/home OMARCHY_PATH=${OMARCHY_PATH@Q} XDG_CACHE_HOME=${work@Q}/home/.cache QT_QPA_PLATFORMTHEME= QT_STYLE_OVERRIDE=; exec timeout 25 quickshell -p ${work@Q}/config --no-color >${work@Q}/log 2>&1"
  hyprctl dispatch "hl.dsp.exec_cmd($(jq -Rn --arg c "bash -c ${launch_cmd@Q}" '$c'), { float = true, no_initial_focus = true })" >/dev/null

  local i
  for i in $(seq 1 60); do
    if grep -qE "VERIFY_DONE|VERIFY_ERROR" "$work/log" 2>/dev/null; then
      break
    fi
    sleep 0.5
  done
  sleep 0.5

  pgrep -f -- "quickshell -p $work/config" | xargs -r kill 2>/dev/null || true

  if [[ -f "$work/log" ]]; then
    cp "$work/log" "$proof_dir/quickshell.log"
  fi
  if [[ -f "$iso_state_path" ]]; then
    cp "$iso_state_path" "$proof_dir/stocks.json"
  fi

  local state_line=""
  if [[ -f "$work/log" ]]; then
    state_line="$(sed -n 's/^.*VERIFY_STATE //p' "$work/log" | tail -n 1)"
  fi
  if [[ -n $state_line ]]; then
    if jq . <<<"$state_line" > "$proof_dir/state.json" 2>/dev/null; then
      :
    else
      printf '%s\n' "$state_line" > "$proof_dir/state.json"
    fi
  fi

  local real_state_after
  real_state_after="$(file_sha_or_missing "$real_state_path")"
  if [[ $real_state_before != "$real_state_after" ]]; then
    printf 'NOTE host stocks.json hash changed during run (%s -> %s)\n' "$real_state_before" "$real_state_after" >&2
  fi

  local failed=0
  local verify_errors=""
  local plugin_problems=""
  if [[ -f "$work/log" ]]; then
    verify_errors="$(grep "VERIFY_ERROR" "$work/log" | sed 's/^.*VERIFY_ERROR //' || true)"
    plugin_problems="$(grep -E "WARN|ERROR" "$work/log" | grep -F "$REPO_ROOT" || true)"
  fi

  if [[ -z $state_line ]] || ! grep -q "VERIFY_DONE" "$work/log" 2>/dev/null; then
    printf 'FAIL scenario=%s did not finish cleanly\n' "$scenario" >&2
    failed=1
  fi
  if [[ -n $verify_errors ]]; then
    printf 'FAIL verify errors:\n%s\n' "$verify_errors" >&2
    failed=1
  fi
  if [[ -n $plugin_problems ]]; then
    printf 'FAIL plugin QML warnings/errors:\n%s\n' "$plugin_problems" >&2
    failed=1
  fi
  if [[ -s "$proof_dir/state.json" ]]; then
    local failed_assertions
    failed_assertions="$(jq -r '.assertions // {} | to_entries[] | select(.value == false) | .key' "$proof_dir/state.json" 2>/dev/null || true)"
    if [[ -n $failed_assertions ]]; then
      printf 'FAIL assertions:\n%s\n' "$failed_assertions" >&2
      failed=1
    fi
  fi

  printf 'proof: %s\n' "$proof_dir"
  if [[ -d $proof_dir ]]; then
    ls -1 "$proof_dir"
  fi
  return "$failed"
}

main() {
  local cmd="${1:-}"
  if [[ -z $cmd ]]; then
    usage
    return 2
  fi
  shift

  case "$cmd" in
    doctor) cmd_doctor "$@" ;;
    validate) cmd_validate "$@" ;;
    bar-look) cmd_bar_look "$@" ;;
    drive) cmd_drive "$@" ;;
    cleanup) cmd_cleanup "$@" ;;
    -h|--help|help) usage ;;
    *)
      printf 'Unknown command: %s\n' "$cmd" >&2
      usage
      return 2
      ;;
  esac
}

main "$@"
