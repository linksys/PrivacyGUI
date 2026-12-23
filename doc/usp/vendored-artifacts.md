# Vendored USP Artifacts

Files in this repo that are built or generated from `linksys/usp_framework` and checked in as-is. This is the single source of truth for their upstream origin and current version.

**Not the only vendored artifacts.** `web/assets/canvaskit.{js,wasm}` are also hand-copied and committed, from the pinned Flutter SDK rather than from `usp_framework`. They have their own manifest and update procedure in `doc/web/vendored-canvaskit.md`. They were missing from every manifest in the repo until #1316, which is how a 3.44.0 CanvasKit survived CI's move to 3.47.0 unnoticed.

## Upstream

- **Local path**: `linksys/usp/usp_framework/`
- **Repo**: `github.com/linksys/usp_framework`

## Manifest

**Last updated**: 2026-12-07 (usp-client 0.17.0, linksys/usp_framework#130, #2049; see below). Before that 2026-11-11 (usp-client 0.16.0, linksys/usp_framework#61 and #118, #1787). Before that 2026-11-09 (usp-client 0.14.0, linksys/usp_framework#114). Before that 2026-10-27 (all of `lib/generated` on usp-codegen 0.19.0, from `usp_framework` `main` @ `3d0bbef`, #1654; see below)

The web package records reviewed `usp_framework` commit
`9e82886c3d4150453899e0f0a4002678ae1cdab5`, the commit CI built the 0.17.0
package from (run 47271942255, artifact `usp-client-wasm-9e82886c…`, whose
`artifact-manifest.json` binds the bytes to that commit). It reached `main` as
`b9781b3` (PR #131, linksys/usp_framework#130). The `pkg/` files there are
byte-identical to the artifact: all three match its SHA-256 digests and
upstream's git blobs. The PR's last commit, `f0226ae`, changes only a doc
comment in `src/error.rs`, which leaves the built files identical. It was built
with both the `wasm` and `websocket` features. Since #1874 the app needs only `wasm`: nothing calls the WebSocket
exports, and `tools/usp_boundary/verify_artifacts.py` no longer requires them,
so a package built without `websocket` passes the gate.

**0.17.0 adds two things, and nothing a two-argument caller sees changes
(linksys/usp_framework#130, #2049).**

- **`operate(command, args, commandKey?)`:** the caller can name the Operate's
  `command_key` (TR-369 §7.7.7.1). Left out, `null` or `""`, the client mints a
  UUID v4 as before, and `result.data.commandKey` is the key that was sent.
  `SseOperationAwaiter` mints the key itself and tracks the operation under it
  before the request goes out, so a lost response can still be reconciled from
  Guardian's store.
  - The Dart binding declares the parameter required-nullable, not optional:
    `UspClientWeb.operate` always passes it, and
    `tools/usp_boundary/check_boundary.py` reads the parameter count exactly.
- **A non-2xx answer keeps its body:** each `kind: request` entry for it in
  `result.errors` carries `httpStatus`, and `httpBody` when the body was not
  empty. `errorMessage` is unchanged. The app reads the body's `code` and
  `errorMessage` on `actions/usp` (#2049): `UspClient` appends them to the
  string it throws (`describeHttpErrorBody`) and `parseUspError` reads them
  back. Guardian's `400 SESSION_EXPIRED` then reaches the session gate like a
  401, and its `400 USP Device offline` enters the recovery wait
  (`UspClient.onDeviceOffline`). Both bodies were measured on QA on
  2026-12-08 and are pinned in `test/web/usp_operate_errors.json`. The
  stream's empty `500` waits on CLOUD_GUARDIANS#312 item 1 (#2069).

Checked on the bench before the release with a local build of the same source
(2026-12-04, M60 `2.0.4.26112801`, local and Remote Assistance, 12/12).

**0.15.0 and 0.16.0 change how a failed call reads (#1787).** 0.15.0 (PR #119,
linksys/usp_framework#61): a request the router refuses as a whole (a USP
`Error`) keeps the router's code and message, where it used to be a 9999
wrapping `Protocol error: … Received error response: … (code: N)`; an answer
the client cannot decode is 9998 (`Protocol error: …`) and input it refuses is
9997 (`Validation error: …`), both 9999 before; a transport failure has one
`Transport error: ` prefix instead of two. 0.16.0 (PR #121,
linksys/usp_framework#118) adds `result.errors`, a list of
`{ kind, path?, errorCode, errorMessage }` next to the `error` map, which is
deprecated and goes in the next minor release. `UspClient` reads a Get and an
Operate by it: an entry of `kind: request` is the call failing as a whole, and
throws; `kind: path` is one path (a Get's 7026, a command the router refused).
A router code under `kind: request` is rethrown as `Protocol error: … (code: N)`,
the shape 0.14.0 gave it, so `mapUspErrorToServiceError` maps it as before: a
7016 for a mesh node that has left is still `ResourceNotFoundError`. Writes
read the same list (`UspResultParser`): one failure per entry, its `kind`
carried for the log and deciding nothing, so a write still reads as success,
partial success or failure by `success` and whether any entry is there. A
refused atomic write carries the router's code under `kind: request`. Nothing
in the app reads the `error` map any more, so the client release that drops it
needs no app change; the list also keeps a second entry under a path the map
would overwrite. `test/web/usp_operate_test.mjs` runs the
vendored client from Node against `test/web/usp_operate_errors.json`, the same
fixture the Dart mapping tests read.

0.14.0 was built from `d5604633785091f94d93c9a992f3848ece7fb6e8` (run
42589938930), and reached `main` as `381d69f` (PR #116,
linksys/usp_framework#114).

**0.14.0 changes what a refused Add returns.** An agent that creates an object
but refuses some of its parameters reports each one in AddResp's
`OperationSuccess.param_errs`. The client sends every Add parameter with
`required: false`, so FL-WRT's FWDEV#204 checks land there, and 0.13.0 dropped
them: a refused Add answered as a clean success. 0.14.0 keeps `success: true`
and the instance in `data.instances`, since the row does exist on the router,
and adds one `error` entry per refused parameter, keyed
`<instance path><param>`. `UspResultParser.parseAddResult` reads that as a
`UspPartialSuccess`, so the services that add rows now report a failed save.
Measured, 2026-11-09: the bench's captured response to a 26th port trigger
(FW 2.0.4.26103108) decodes under 0.13.0 as a clean success, and under 0.14.0
with `Device.NAT.PortTrigger.26.Port` →
`ErrorTooManyRules: at most 25 port triggering rules.` (code 7005).
**The half-written row stays on the router**, so the app deletes it:
every service that adds rows parses the Add with
`parseAddRemovingRefusedRows` (`lib/page/_shared/services/refused_add_service.dart`;
batch saves call it through `BatchTally.recordAdd`). It deletes each instance
row a failure names, highest number first, and never a table path. When that
was every row the Add created, the Add reads as a complete failure, so the
page keeps the user's edit. Otherwise it stays a partial success, and the page
reads the router again. Port forwarding, IPv6 port services and DMZ do that
through `saveReadingBackAfterPartialWrite`
(`lib/framework/preservable_notifier_mixin.dart`), which also makes the next
Save read the router first when that re-read fails. DHCP reservations (#1698)
and static routes re-read after any failed save, since a refused Set there
still writes the rest, through `saveReadingBackAfterFailure`, which keeps the
same read-first rule. The dashboard's quick adds (port forwarding, DHCP)
refresh their card after a failure. DHCP's batch save moved to `BatchTally`
at the same time: it used to log a partial result and report it as saved.
`required: true` is linksys/usp_framework#115, still open.

0.13.0 was built from `d135f4df` (merged `main`, PR #59, the unmodified
Broadband Forum USP schemas, which fixed `OperateResp` swallowing synchronous
failures). Machine-verifiable local hashes and the
reviewed upstream paths are recorded in `web/usp-artifacts.json`. Consumer CI
does not authenticate the cross-repository commit reference; the producer
repository owns the source-to-committed-package rebuild gate.

The generated TypeScript surface includes `UspClient.subscribe()` and
`unsubscribe()`, but PrivacyGUI intentionally does not bind those methods.
Application subscriptions go through the authenticated `UspBridgeClient` and
SSE lifecycle instead. `tools/usp_boundary/policy.json` records that decision
and fails if either the upstream method or the consumer policy disappears
without review.

| # | Artifact | Version | Checked-in path | Upstream source |
|---|----------|---------|-----------------|-----------------|
| 1 | `usp-codegen` (Mach-O arm64) | **0.19.0** | `tools/usp-codegen` | `usp-codegen/bin/usp-codegen` (built from `src/` via `Makefile.standalone`) |
| 2 | `usp_client.js` | **0.16.0** | `web/usp_client.js` | `usp-client/pkg/usp_client.js` |
| 3 | `usp_client_bg.wasm` | **0.16.0** | `web/usp_client_bg.wasm` | `usp-client/pkg/usp_client_bg.wasm` |
| 4 | `usp_client.d.ts` | **0.16.0** | `web/usp_client.d.ts` | `usp-client/pkg/usp_client.d.ts` |

## Derived (generated locally, not copied)

`lib/generated/*.g.dart` is produced on this machine by running `tools/usp-codegen` against `usp_framework/usp-definitions/`. Its output is a function of:
- the codegen binary version above, and
- the YAML snapshot in `usp_framework/usp-definitions/` at generation time.

The YAML definitions are **not vendored** into this repo and individual definitions commits are **not pinned** here. `lib/generated` is regenerated from the fork clone's latest `main`, so re-run the codegen (Update procedure step 2) when you need the output to be current rather than assuming what is checked in already is.

**All of `lib/generated` is on 0.19.0 (#1654).** It was generated from `usp_framework` `main` @ `3d0bbef`. 0.18.x reads every multi-instance table as a list, so a service picks the row it uses itself: the LAN DHCP pool by `Alias == dhcp-lan`, the firewall chain by `Name == Defaults Configuration`, the DHCP client of the WAN by its `Interface`, the routing table as the first router. 0.19.0 also checks the required leaves of every child, flattened and `interfaces:` row, so a row missing one fails the whole `fetch()` with 9998 instead of reading defaults; a test fixture must give each row every required leaf. `dynamic_routing` (#1100) and `data_elements_mlo_clients` (#1686) first came in on 0.18.1, and their 0.19.0 output is the same. Every definition has a consumer, so a full regeneration copies every file it writes. `ble_onboarding` (#879), `data_elements_network_operations` and the `X_LINKSYS_SupportedOperations` / `X_LINKSYS_DetectedName` leaves (#876, #1719) came in on earlier codegen; their 0.19.0 output has the same fields and paths, and adds the required-leaf check (issue #1730 re-checks `ble_onboarding` on a bench). `tr181_paths.g.dart`, which was not codegen output and never regenerated, was deleted in #1836 with the USP Test Console, its only consumer.

**`data_elements_network.g.dart`, `data_elements_network_operations.g.dart` and `device_operations.g.dart` carry linksys/usp_framework#98 (#876).** They were first generated with 0.17.0 as below, and are now 0.19.0 output like the rest of `lib/generated` (#1654). #98 (FWDEV#225, merged 2026-10-23 as `8da6818`) adds FWDEV#202's `X_LINKSYS_SupportedOperations` leaf (`data_elements_network.yaml` 2.1.0), the `rebootNode` / `factoryResetNode` commands (`data_elements_network_operations.yaml` 1.1.0), and the children-first timing on `Device.Reboot()` / `Device.FactoryReset()` (`device_operations.yaml` 1.0.1, descriptions only). They were first generated contract first from #98's head `1fe6fd4`, then regenerated from upstream `main` at `3d0bbef` once it merged; #97 was the first PR for the same definitions and was closed in its favour. The 0.17.0 binary is the one checked in before #1597 (`git show abe529d33^:tools/usp-codegen`): `data_elements_network` is still on 0.17.0, and 0.18.1 rewrites 377 lines of it. Generated from upstream `main` before #98, 0.17.0 reproduces the earlier checked-in `data_elements_network.g.dart` byte for byte, so the diff is #98's additions alone; `device_operations.g.dart`'s diff is its two doc comments. `data_elements_network_operations.g.dart` is new (upstream has had `InitiateWPSPBC()` in it without a generated file here) and `index.dart` got its export by hand. **Recheck after #98 merged (#876):**
1. ~~Regenerate the three files from upstream `main` with the 0.17.0 binary and diff against the contract-first output.~~ **Done 2026-10-27** at `3d0bbef`: `data_elements_network.g.dart` unchanged; four doc comments changed, none of the code. `rebootNode` / `factoryResetNode` now say a freshly joined agent reads `""` until its capabilities reply, and `Device.Reboot()` / `Device.FactoryReset()` say the children are "commanded" first rather than all reboot first (#98 review W1/W2).
2. ~~Confirm upstream kept `supportedOperations` as `optional: true`.~~ **Done 2026-10-27**: it is, at `3d0bbef`. (It is fetched in the same `Device.*.` batch as the whole topology, and an unknown wildcard leaf in that batch is a per-path 7026 on 2.0.3.26102008, measured 2026-10-22.)
3. Re-read `X_LINKSYS_SupportedOperations` on a bench with a Linksys agent and, if one is available, a third-party one: `Reboot,FactoryReset` on the first, empty on the second. #98's review also expects `""` on a Linksys agent until its capabilities reply arrives; measure how long a freshly joined node shows no actions.
4. Re-check the error codes on an agent: 7022 when it does not confirm, 7016 for a row that is gone, and the 25 s cap with one resend. The page's messages are written against those (`usp_node_detail_view.dart`, `_nodeActionFailureText`).
5. ~~Re-measure the controller's `Device.Reboot()` with agents attached against the Administration recovery cooldown (#876 item 7).~~ **Superseded by linksys/Architecture#195 (#1777):** `Device.Reboot()` acts on the controller alone once linksys/feed_usp#79 is in the image, and the whole network is `X_LINKSYS_RebootAll()`, whose countdown starts when `NetworkActionStatus` reads `Completed` rather than at the reply. The measurement moved to the #113 recheck list below, item 3.
6. ~~Measure what a child that missed a controller reset looks like, and reword `factoryResetMeshMessage` then.~~ **Superseded by linksys/Architecture#195 (#1777):** `X_LINKSYS_FactoryResetAll()` resets the controller even when an agent does not confirm, as LinksysWRT 1.0 did, and names that agent in a syslog warning; the agent keeps the old network until it is reset with its button. `factoryResetMeshMessage` is kept as it is (decided 2026-11-12).


**`connected_devices.g.dart` carries `X_LINKSYS_DetectedName` (#1719).** #99 merged into upstream `main` and the file is now 0.19.0 output from `3d0bbef` (#1654), with the same fields, paths and `linksysDetectedName` parse as the 0.17.0 output described next. It was 0.17.0 output, like the rest of the 0.17 set, from upstream `main` at `89edd33` (`connected_devices.yaml` 2.1.0) with one optional, read-only leaf added locally: `linksysDetectedName` on `.X_LINKSYS_DetectedName`, which linksys/FWDEV#224 specifies and linksys/feed_premium#61 implements. Without the local leaf, the same command reproduces the checked-in file before #1719 byte for byte after formatting. The definition is linksys/usp_framework#99 (`connected_devices.yaml` 2.2.0, open), and its YAML at `bb261cb`, applied to `89edd33`, generates this file byte for byte after formatting (checked 2026-10-22). Once #99 merges, regenerate this one file with 0.17.0 from merged `main` and diff it against this one; a difference in anything but the description is a contract change to read before taking it.

**`gre_tunnels.g.dart`, `l2tp_tunnels.g.dart` and `wan_settings.g.dart` are contract first (#839, #840).** They are 0.19.0 output from `usp_framework` `main` @ `3d0bbef` plus linksys/usp_framework PR #105 (branch `feat/usp-definitions-wan-tunnel-interface-lowerlayers`, open): `gre_tunnel.yaml` / `l2tp_tunnel.yaml` 2.2.0 add the tunnel's `Interface.` child with `single: true` (an optional `Alias`, read only so the row is listed), `wan_settings.yaml` 4.2.0 adds the WAN's `LowerLayers`, read-only and required, and `ppp_interface.yaml` 1.2.0 changes only a description. Every other file the same command writes is unchanged. Each tunnel row now carries its interface's `instancePath`, which the service writes to `PPP.Interface.{i}.LowerLayers`, and the PPP row is the one the WAN's `LowerLayers` names (bench 2.0.3.26102008, see `doc/usp/issues/wan-fixed-instance-rows.md`). **Recheck once it merges:**
1. Regenerate the three files from `main` once linksys/usp_framework PR #105 merges and diff them against these; anything but a description is a contract change to read first.
2. ~~On an image with linksys/feed_usp PR #68 (PPP `LCPEcho` writable), save Keep Alive once and read `LCPEcho`, `LCPEchoRetry` and `LCPEchoAdaptive` back.~~ **Done 2026-10-28** on `2.0.3.26102124`, which has that PR: `LCPEcho` takes 20–180 and refuses 19 and 181, and one Set of `LCPEcho` 60, `LCPEchoRetry` 5, `LCPEchoAdaptive` false leaves uci `keepalive` `5 60` and `keepalive_adaptive` `0`. A PPPoE WAN went Keep Alive → On Demand (`IdleDisconnectTime` 900) → Keep Alive, and `ConnectionTrigger` = `AlwaysOn` cleared `demand` by itself.
3. Read `Device.Ethernet.VLANTermination.{i}` and the WAN's `LowerLayers` chain with VLAN tagging on, on an image with FWDEV#231's preconfig row; the page takes the only VLAN row until then.
4. Ask FW which `Device.IPv6rd.InterfaceSetting.{i}` row is the WAN's: with 6rd on, `TunneledInterface` stays empty on every row on `2.0.3.26102008`. The page takes the first row the table lists, which there is the row mapped to `network.wan6rd`.

**`system_info.g.dart` carries `hostName` (#1751).** It is 0.19.0 output from `usp_framework` `main` @ `4eabb53`, the merge of linksys/usp_framework#108: `system_info.yaml` 2.4.0 adds `hostName` on `.HostName`, read-only and optional, which the controller's name falls back to before its model (`MeshNetworkBuilder`, master branch). `lan_network_info.yaml` already reads the same leaf and keeps the write. It was first generated contract first from #108's branch (`5ccebaa`, on `a19b9d5`, the merge of PR #105); #107 was the same commit from a fork, closed because CI does not run on fork PRs there. **Recheck after #108 merged:** ~~regenerate `system_info.g.dart` from merged `main` and diff it against the contract-first output.~~ **Done 2026-11-02** at `4eabb53`: byte-identical, and every other file the command writes is unchanged, `gre_tunnels.g.dart`, `l2tp_tunnels.g.dart` and `wan_settings.g.dart` included, so the checked-in output of PR #105's head agrees with merged `main` too; `index.dart` comes out in a different order with the same exports and is left as checked in.

**`mac_filter_network.g.dart` and `subscriptions.g.dart` carry the MAC filter mode subscription (#1755).** They are 0.19.0 output from `usp_framework` `main` @ `4eabb53` with `mac_filter_network.yaml` replaced by its 1.1.0 from linksys/usp_framework#112, which has since merged as `298af0d`. The 1.1.0 file adds a ValueChange subscription, `mac-filter-mode-valuechange`, on `Device.WiFi.DataElements.Network.X_LINKSYS_MACFilterMode` alone. The two files differ from `4eabb53`'s output only by that subscription: a `subscribe()` method the app does not call, and one `coreSubscriptions` row, which a session registers only on firmware with `wifiMacFilter` (`coreSubscriptionsFor`). Every other file the same command writes is unchanged, and with the base YAML the command reproduces both checked-in files byte for byte. They are not generated from `main` because `main` has since gained `dynamic_dns.yaml` (#641), whose `ddns-valuechange` would enter `coreSubscriptions` with no consumer here. **Recheck after #112 merged:** ~~regenerate the two files from merged `main` and diff them against these.~~ **Done 2026-11-05** at `298af0d`, the merge of linksys/usp_framework#112: `mac_filter_network.g.dart` is byte-identical, and `subscriptions.g.dart` differs only by the `ddns-valuechange` row, which stays out until #641 consumes it. Until then, regenerate `subscriptions.g.dart` with `network/dynamic_dns.yaml` left out of the definitions directory, so the row does not come back; never delete it from the output by hand. **#641 now consumes it** (below), so this exclusion no longer applies.

**`dynamic_dns.g.dart` and `subscriptions.g.dart` carry Dynamic DNS (#641).** They are 0.19.0 output from `usp_framework` `main` @ `dba763c`, taken with `git archive upstream/main usp-definitions` as #1782 did, which holds `network/dynamic_dns.yaml` 1.0.0 from linksys/usp_framework#111 (merged 2026-11-04). Only these two files are taken, and `index.dart` gets the `dynamic_dns.g.dart` export by hand. `subscriptions.g.dart` differs from the checked-in file only by the `ddns-valuechange` row — ValueChange on `Device.DynamicDNS.Client.` — which the DDNS page's status now reads through `InvalidationDomain.dynamicDns`. The same command still rewrites `data_elements_network.g.dart`, `data_elements_network_info.g.dart`, `data_elements_network_operations.g.dart` and `device_operations.g.dart` (linksys/usp_framework#113, which belongs to #1777) and reorders `index.dart`; those were left as checked in, as #1782 left them, until #1777 took them (below). From here on `subscriptions.g.dart` is generated **with** `dynamic_dns.yaml`. PR #111's merge gate was a bench read, recorded here because the PR merged without one: on an M60-US at 2.0.4.26110110 (2026-11-11), `obuspa -c get Device.DynamicDNS.` serves all 14 paths of the definition with the shipped rows — `Server.1` DynDNS and `Server.2` No-IP enabled, `Client.1` and `Client.1.Hostname.1` disabled, `Client.1.Password` `""`, `Client.1.Interface` `""` (present, not absent), `Hostname.1.LastUpdate` `0001-01-01T00:00:00Z`. `Client.Server` and `Client.Interface` accept a path with or without the trailing dot and read back without it; the page writes the dotless form. A Set of `Client.Server` to `""` is refused (`This Server object has no ServiceName`, 7002), which the page never sends: "Disabled" writes `Enable` alone. The push the subscription relies on, which #111's review left unverified, holds on the same bench: with a ValueChange subscription on `Device.DynamicDNS.Client.`, the agent sends a Notify for `Client.1.Status`, `Client.1.LastError` and `Client.1.Hostname.1.Status` each time the updater moves them, and none for `Password`. Saving No-IP with a made-up account read `Connecting` / `NO_ERROR` / `Updating`, then within 4 s `Error` / `CONNECTION_ERROR` / `UpdateNeeded`, the WAN address being private (`192.168.200.118`); with `ddnsmngr.global.upd_privateip` set to `1` for the test it read `Error` / `AUTHENTICATION_ERROR` / `Error` within 7 s. `Enable` false then read `Disabled` and kept `Username`. Everything was put back to the shipped rows afterwards.

**`wi_fi_radios.g.dart` carries `channelsInUse` (#1782).** It is 0.19.0 output from `usp_framework` `main` @ `5292301`, which contains linksys/usp_framework#120 (merged 2026-11-11 as `5887110`): `wi_fi_radios.yaml` 1.2.0 adds `channelsInUse` on `.ChannelsInUse`, read-only, a required `string`, and says `channel` is the configured channel. Generated with `network/dynamic_dns.yaml` left out, as above, from `git archive upstream/main usp-definitions` rather than from the fork clone's checkout. Only this file is taken. The same command also rewrites `data_elements_network.g.dart`, `data_elements_network_info.g.dart`, `data_elements_network_operations.g.dart` and `device_operations.g.dart`; that is linksys/usp_framework#113 (Architecture#195, whole-network `X_LINKSYS_RebootAll()` / `X_LINKSYS_FactoryResetAll()`, the action-status leaves, and `Device.Reboot()` / `Device.FactoryReset()` described as this node only), which belongs to #1777 and was left as checked in until #1777 took it (below). With the definitions of `298af0d` the command reproduces every checked-in file byte for byte except `index.dart`'s order. Because the new leaf is required, a radio row without it fails `WiFiRadios.fetch()` with 9998; demo mode and the E2E runs read the canonical fixture in linksys/PrivacyGUI-USP-E2E, whose radios gain it in linksys/PrivacyGUI-USP-E2E#179.

**`data_elements_network.g.dart`, `data_elements_network_info.g.dart`, `data_elements_network_operations.g.dart` and `device_operations.g.dart` carry linksys/usp_framework#113 (#1777).** They are 0.19.0 output from `usp_framework` `main` @ `dba763c`, taken with `git archive dba763c usp-definitions`, which holds #113 (merged 2026-11-09 as `2ac8ad9`; linksys/Architecture#195). `data_elements_network_operations.yaml` 1.2.0 adds `rebootAll` / `factoryResetAll` on `Network.X_LINKSYS_RebootAll()` / `X_LINKSYS_FactoryResetAll()`; `data_elements_network_info.yaml` 1.1.0 adds `networkActionStatus` on `Network.X_LINKSYS_NetworkActionStatus`; `data_elements_network.yaml` 2.2.0 adds `nodeActionStatus` on `Device.{i}.X_LINKSYS_NodeActionStatus`; `device_operations.yaml` 1.0.3 describes `Device.Reboot()` / `Device.FactoryReset()` as acting on this node only, descriptions only. Both new leaves are read-only and optional. Every other file the command writes is unchanged, and `index.dart` comes out in a different order with the same exports and is left as checked in. On firmware without the leaves — 2.0.4.26110110 refuses a Get of `NetworkActionStatus` as not in the schema — each `fetch()` that carries one still succeeds with it absent, because a path the router does not have is a per-path 7026 that `UspClient.extractGetResult` leaves out. `UspAdminService` does not use the generated `DataElementsNetworkInfo.fetch()` for the status: it polls the one leaf with `fresh: true`, past the throttler's cache. `nodeActionStatus` has no consumer: per-node progress is not shown (#1777 item 6, item 4 below). **Recheck on the first image with linksys/feed_usp#79 and linksys/targets#316 (#1777):**
1. `NetworkActionStatus` is present with the mesh on and absent with it off, and reads `""` before any whole-network action. The app picks the command on presence alone (`UspAdminService.readNetworkActionStatus`), so a leaf that is absent on a meshed controller would send `Device.Reboot()` and restart the controller only. A read the router answers with a per-path error other than `7026` reads as absent too, because `UspClient.extractGetResult` throws only for a Get that failed as a whole (usp-client 0.16.0 `kind: request`, #1787) and leaves a failed path (`kind: path`) out; check that the leaf answers without one from the moment the controller accepts a login, right after boot included. **Measured 2026-11-12** on `2.0.4.26111122` with the mesh on: present, `""` before any whole-network action and again once the controller is back up after one, and found by the press-time read on each of three presses. Still open: the mesh off, and right after boot.
2. The reply's shape: `Status` `Started` in the output, and a second call while one runs refused with 7002. `UspAdminService` reads 7002 from the refusal's code and `Busy` from the output; record which one the agent sends, and what a `Failed` reply carries. linksys/FWDEV#202 (2026-11-12, through obuspa on the controller) has `7002` with `Status` `Busy`, sent only while the controller waits for agents; between `Completed` and the controller going down, a second call returns `Started` and starts the sequence again. What reaches the app is not measured yet: it needs an agent that is slow to confirm, or offline, so that `Running` lasts.
3. ~~`NetworkActionStatus` goes `Running` → `Completed` while the app reads it every 2 s, then the controller goes down: measure how long after `Completed`, against the 60 s (reboot) and 90 s (factory reset) cooldown that starts there, with at least one agent attached.~~ **Done 2026-11-12** on `2.0.4.26111122`: `Running` was never read. With no agent the leaf went from `""` to `Completed` between two reads 30 ms apart; with one agent the start, the agent's confirmation and `Completed` fell in the same second of the syslog. obuspa kept answering for 2 s after `Completed` with no agent and for 5 s with one, inside the countdown that starts there, and the app showed "Router reboot complete" 70–80 s after Confirm in both.
4. ~~Per-node progress (#1777 item 6): during a Reboot All, read `NodeActionStatus` on each agent row, for how long it can be read, and whether a row stays while its node restarts.~~ **Done 2026-11-12** on `2.0.4.26111122`, one agent over Wi-Fi backhaul: the agent's row read `Confirmed` from the first read after the action until obuspa stopped answering, and was still there then; the controller's own row read `""`. `Waiting` and `Sending` were never read. Per-node progress is not shown (#1777, decided 2026-11-12).
5. With the browser connected through an agent: the status read fails when that agent goes down, and the wait counts down from that failure. Record whether the probe then finds the controller still up, before its own turn.
6. ~~On firmware without the leaf — 2.0.4.26110110 already, no new image needed: one Reboot from the Administration page still sends `Device.Reboot()`. That rests on usp-client 0.16.0 reading the router's answer to a Get of one unknown path as `kind: path`, a per-path 7026, which is what FW 2.0.3 sent before 0.16.0 (measured 2026-10-13). If the router refused that Get as a whole instead (`kind: request`), the press would send nothing.~~ **Done 2026-11-12** on `2.0.4.26110110`: the router answered the press-time Get of the leaf as not in the schema, and `Device.Reboot()` went out in the same second.

**`data_elements_network.g.dart` and `subscriptions.g.dart` carry the mesh node subscriptions (#1828).**
- **Source:** 0.19.0 output from `usp_framework` `main` @ `bb9feda`, the merge of linksys/usp_framework#123 (2026-11-18), taken with `git archive bb9feda usp-definitions`.
- **What the definition adds:** `data_elements_network.yaml` 2.3.0 adds two subscriptions on its `multiInstance`, `Device.WiFi.DataElements.Network.Device.`: `mesh-nodes-objectcreation` (ObjectCreation) and `mesh-nodes-objectdeletion` (ObjectDeletion).
- **What the two files gain:**
  - `data_elements_network.g.dart` gains `subscribeObjectCreation()`, `subscribeObjectDeletion()` and `subscribeAll()`, which the app does not call.
  - `subscriptions.g.dart` gains the two `coreSubscriptions` rows. Every session registers them, with no capability gate.
- **Consumer:** `dataInvalidationProvider` maps the pushes to `InvalidationDomain.meshNodes`, and `DevicesDataNotifier` re-reads DataElements on it.
- **The rest of the output:** every other file the command writes is unchanged. `index.dart` comes out in a different order with the same exports and is left as checked in.
- **Firmware side,** measured on 2.0.4.26111122 before #123 merged (#1828):
  - the controller sends each event in the same second as `DeviceNumberOfEntries` changes;
  - a phone's station removed from and added to a controller BSS sends neither; stations on an agent's BSS and MLO stations were not tried;
  - a local session receives both.
  - Remote Assistance was not tried.

**`connected_devices.g.dart` carries `X_LINKSYS_IsMeshNode` (#1443).**
- **Source:** 0.19.0 output from `usp_framework` `main` @ `ff67c76`, the merge of linksys/usp_framework#124 (2026-11-23), taken with `git archive ff67c76 usp-definitions`.
- **What the definition adds:** `connected_devices.yaml` 2.3.0 adds `linksysIsMeshNode` on `Device.Hosts.Host.{i}.X_LINKSYS_IsMeshNode`, a read-only, optional `boolean`. Firmware sets it when the row's MAC has been a DataElements `Device.{i}.ID` and never clears it, so the row keeps it while the node is offline and until the row ages out.
- **What the file gains:** the field, its path in the `Device.Hosts.Host.*` batch, and a parse that reads `true`, `"true"` and `"1"` as true. It is null when the router leaves the leaf out.
- **Consumer:** `MeshNetworkBuilder` builds an offline extender from a row that carries the flag and matches no DataElements agent, whether the row is active or not; the duration is counted only from an inactive row's `ActiveLastChange`.
- **How the app reads an active flagged row:** the definition says a row whose flag is true and that no DataElements Device lists is a node not in the mesh. With `Active` true it is on the LAN, rejoining or removed from the mesh, and how to show it is the consumer's choice (linksys/usp_framework#127, 2026-11-25). The app shows it as an offline node on its way back: a Linksys node that is factory reset and wired to the controller joins the mesh by itself, and a node that restarts is on the LAN before DataElements lists it again. `MeshNetworkBuilder`'s class doc gives the reasoning and the known limitation it costs (#1443). linksys/usp_framework#127 changes one parameter description and the header comment, neither of which usp-codegen writes out, so the file generated from `ff67c76` stays current for this field.
- **The rest of the output:** every other file the command writes is unchanged. `index.dart` comes out in a different order with the same exports and is left as checked in.
- **Firmware side:** linksys/feed_usp#89 (hostmngr, merged 2026-11-23).
  - Measured on a controller at `2.0.4.26112201` with an agent at `2.0.4.26111122` (#1443):
    - the leaf reads 1 on the agent's row only;
    - it stays 1 while the agent is powered off and across a controller reboot;
    - it reads 0 until the agent is back in DataElements on the first boot after an upgrade from firmware without it. Firmware expects this: the old firmware recorded no flag, so a node gets it at the first DataElements read that lists it. This happens once, on that boot, and only to a node not in the mesh during it. The definition states the symptom too (linksys/usp_framework#127).
  - **Firmware without the leaf is out of scope** while FL-WRT 2.0 has not shipped (decided on #1443). That covers anything before linksys/feed_usp#89, such as `2.0.4.26111122`. On such a build it is not measured whether the `Device.Hosts.Host.*` batch still succeeds with the leaf absent. It could answer a per-path 7026 for the unknown path, which `UspClient.extractGetResult` leaves out, as measured for the optional DataElements leaves above. Or it could refuse the whole Get (`kind: request`); `ConnectedDevices.fetch` would then throw, and the device list, topology and dashboard would fail. Measure this before supporting such a build.

**`connected_devices.g.dart` also carries `WANStats` (#1927).**
- **Source:** 0.19.0 output from `usp_framework` `main` @ `d601860`, the merge of linksys/usp_framework#126 (2026-11-24), taken with `git archive d601860 usp-definitions`. It was first generated contract first from #126's head `fbe5a02`, on `main` @ `ff67c76` (the merge of #124). Only this file is taken: the same command also writes #125's temperature sensors into `system_info.g.dart`, which belongs to #1926 and is left as checked in, and reorders `index.dart`. When `dev-2.7.5` was merged in on 2026-11-26, after the #1443 output above, the file was generated again from `d601860` and from `main` @ `830e771` (#127 rewords `linksysIsMeshNode`'s description). Both gave this file byte for byte.
- **What the definitions add:** `connected_devices.yaml` 2.4.0 (#126) adds `wanStatsBytesSent` / `wanStatsBytesReceived` on `.WANStats.BytesSent` / `.BytesReceived`. Both are read-only, optional `int`s: the bytes the row's MAC exchanged through the router, added once a connection ends. `linksysIsMeshNode` (2.3.0) is the #1443 field above.
- **What the file gains:** against the #1443 output above, the two fields, the two paths in the table's one Get, and their `int.tryParse`.
- **The rest of the output:** every other file the command writes is unchanged. `index.dart` comes out in a different order with the same exports and is left as checked in.
- **Consumer:** `MeshNetworkBuilder` puts each row's counters on its `ClientDevice` / `ClientInterfaceInfo`. The device detail page shows their sum as Download / Upload.
- **Bench, 2026-11-24 (M60, 2.0.4.26112201):** the exact Get `ConnectedDevices.fetch()` sends (35 paths) went through usp-bridge with the WASM client. Its four counters equal `obuspa -c get` two seconds later. Replayed through `UspClient.extractGetResult`, the generated `fetch()` and `MeshNetworkBuilder`, the same numbers reach both clients. Posted on PR #126.
- **Recheck once #126 merges (#1927):**
  1. ~~Regenerate `connected_devices.g.dart` from merged `main` and diff it against this output. Anything but a description is a contract change to read first.~~ **Done 2026-11-25** at `d601860`: byte-identical to the contract-first output. #126 merged at its head `fbe5a02`, and `connected_devices.yaml` is the same file.
  2. ~~Confirm both leaves are still `optional`. A required counter would fail the whole table on firmware without `WANStats`.~~ **Done 2026-11-25:** both are `optional: true` in the merged YAML.
  3. ~~Before #1927 closes, reboot the router and re-read the counters. The page's "Since the router last restarted" depends on what that shows (#1927 to-do 2).~~ **Done 2026-11-25:** the wired Mac's row read `BytesReceived` 169,930,579 before and 10,412 after the router restarted (twice in between, for reasons not known), so the caption stands. The readings are on #1927.

**`system_info.g.dart` carries the temperature sensors (#1926).**
- **Source:** 0.19.0 output from `usp_framework` `main` @ `d601860`, which holds linksys/usp_framework#125 (merged 2026-11-24), taken with `git archive d601860 usp-definitions`. When `dev-2.7.5` was merged in on 2026-11-26, generating from `main` @ `830e771` (#127) gave this file byte for byte.
- **What the definition adds:** `system_info.yaml` 2.5.0 adds the child table `temperatureSensors` on `.TemperatureStatus.TemperatureSensor.`, with `name` (`.Name`) and `value` (`.Value`, an `int`). Both are read-only and optional. The table is read in the same Get as the rest of DeviceInfo.
- **What the file gains:** `SystemInfoTemperatureSensor`, the `temperatureSensors` list (a required constructor parameter), the two wildcard paths and their parse. A hand-written `SystemInfo(...)` must now pass `temperatureSensors`. The one in `test/core/models/device_info_test.dart` passes `[]`.
- **The rest of the output:** `connected_devices.g.dart` comes out byte for byte as #1927 checked it in (above). `index.dart` comes out in a different order with the same exports and is left as checked in.
- **Consumer:** `UspSystemMonitorService.fetchSnapshot()` picks the row named `cpu-top-thermal` into `SystemSnapshot.cpuTemperatureCelsius`, and treats -274 as no reading. The Device Information card shows the latest snapshot's value.
- **Bench, 2026-11-24 (M60, 2.0.4.26112201):** the exact Get `SystemInfo.fetch()` sends (19 paths) went through usp-bridge with the WASM client. It returned five rows with no per-path error, the same names `obuspa -c get` read, and values within 1 °C a second apart. Replayed through `UspClient.extractGetResult` and the generated `fetch()`, picking by name gave `cpu-top-thermal` = 50. Posted on PR #125.

**`data_elements_network_operations.g.dart` and `data_elements_scan_results.g.dart` carry the radio channel scan (#1778).**
- **Source:** 0.19.0 output generated contract first from linksys/usp_framework#128's head `6219e69` (not merged), on `main` @ `830e771`, taken with `git archive 6219e69 usp-definitions`. First generated from `3650b75`. `ab8e2fd` (FW's answers on #1778) and `6219e69` (review round 1) change descriptions only. Regenerated from `6219e69`, `data_elements_network_operations.g.dart` changes only in `channelScanRequest`'s doc comment. `data_elements_scan_results.g.dart` is byte-identical, because 0.19.0 writes no field descriptions for a read definition. Only these two files are taken. The same command also rewrites `system_info.g.dart` with #125's temperature sensors, which is #1926's (above) and is left as checked in, and reorders `index.dart`; `index.dart` gets the one new export by hand.
- **What the definitions add:**
  - `data_elements_network_operations.yaml` 1.3.0 adds `channelScanRequest` on `Device.WiFi.DataElements.Network.Device.{i}.Radio.{j}.ChannelScanRequest()`, with prplMesh's two inputs `channels_list` (comma-separated channels) and `dwell_time_ms`. On FL-WRT the command is synchronous; its result is a new `ScanResult` instance under that radio.
  - `data_elements_scan_results.yaml` 1.0.0 (new) reads `Device.{i}` → `Radio.{j}` → `ScanResult.{k}.TimeStamp` → `OpClassScan.{l}.OperatingClass` → `ChannelScan.{m}.{Channel, Utilization, Noise, TimeStamp}`. Every child field is optional; only the node id is required.
- **What the files gain:** `DataElementsNetworkOperations.channelScanRequest(client, instance, childInstance, channelsList:, dwellTimeMs:)`, and `DataElementsScanResults.fetch` with `ScanMeshNode` / `ScanRadio` / `RadioScanResult` / `OpClassScan` / `ChannelScan` (`noiseAnpi` for `Noise`). One Get of 8 paths.
- **Consumer:** `ChannelFinderService` (`lib/page/channel_finder/services/`). It sends `ChannelScanRequest()` to each of the controller's radios in turn and takes the newest `ScanResult` whose `TimeStamp` is later than the newest one before the call. `NeighboringWiFiDiagnostic()` is not in any definition: it is async and returns indexed output arguments, which codegen does not model, so the service runs it through `SseOperationAwaiter` and parses `Result.{i}.*` itself.
- **Firmware side:** the per-channel values need linksys/targets#354 (open on 2026-11-26), and the 5 GHz neighbours need linksys/feed_usp#95 (open). Both are in FW's test image `2.0.4.26112521` (#1778).
  - Measured on that image (M60 controller, 2026-11-26): the `ScanResult` was there 4–6 s after the call; `Noise` matched `iw survey dump` on every channel scanned off-channel; `Utilization` was floor(255 × busy / active) on every channel with any busy time.
  - A channel with 0 ms busy time read `Utilization` 10, not 0. Each call added a `ScanResult` instance.
  - FW's answers on #1778 (2026-11-26), not measured yet: the 10 is a WFA certification workaround that sends 0 as 10, and targets#354 now keeps it for a channel with no measurement only, so a measured idle channel reads 0 from the next test image. The controller keeps at most 5 `ScanResult` instances across all radios and devices, drops the oldest, and never reuses a number. The service already takes the newest instance for the radio, so neither changes it.
  - On `2.0.4.26112201` every channel read `Utilization` 10 and `Noise` 0.
- **Recheck once #128 merges (#1778):**
  1. Regenerate both files from merged `main` and diff them against this output. Anything but a description is a contract change to read first.
  2. Confirm every `ScanResult` child field is still `optional`. A required one would fail the whole read on a radio that was never scanned.
  3. On the next FW test image, measure that a measured idle channel reads 0, and that a sixth `ScanResult` drops the oldest.

**`leds.g.dart` carries the node lights (#1898).**
- **Source:** 0.19.0 output (the app's vendored binary) from linksys/usp_framework `main` @ `f3b61a4`, the merge of #129 (2026-12-03). It was generated contract first from #129's head `0aad81f`, then from its review round 1, `266b615`, which made three leaves optional and so changed the file; regenerated from `f3b61a4` with `git archive f3b61a4 usp-definitions`, it is byte for byte the same. Only `leds.g.dart` is taken; the same command writes every other file byte for byte as checked in, and reorders `index.dart`, which gets the one new export by hand.
- **What the definition adds:** `core/leds.yaml` 1.0.0 (new) reads `Device.LEDs.LED.{i}` (`Alias`, `Name`, `Enable`, `Status`, `CyclePeriodRepetitions`, `CycleElementNumberOfEntries`) with its `CycleElement.{j}` rows (`Order`, `Color`, `Duration`). `Status`, `CyclePeriodRepetitions` and `CycleElementNumberOfEntries` are optional, the rest required: one row missing a required leaf fails the whole read with 9998, and the app reads none of the three. `Enable`, `Color` and `Duration` are writable; nothing is added or deleted.
- **What the file gains:** `Leds.fetch` with `Led` / `LedCycleElement`, one Get of 9 wildcard paths; `Leds.update` with `LedUpdate` (`Enable`) and `Leds.updateCycleElements` with `LedCycleElementUpdate` (`Color`, `Duration`).
- **Consumer:** `UspNodeLightService` (`lib/page/node_light/services/`). It matches a row to a node by the AL-MAC in `Alias` (`cpe-<AL-MAC>-<type>`), falling back to the DataElements instance in `Name`, and reads the table again before every Set, because ledsmngr numbers `LED.{i}` 1..N on every read. An empty table is a router without `Device.LEDs`.
- **Firmware side:** linksys/targets selects `CONFIG_PACKAGE_ledsmngr` since `06190e0d2` (2026-11-23); `2.0.4.26111122` still answered `Path is invalid`. Read on the M60 controller with one agent, `2.0.4.26112904`, 2026-12-03, through this app: three rows as the definition describes (the agent's on DataElements `Device.3` was `LED.3`), `Enable` as `"1"`/`"0"`; the agent blinked on `Enable=true` and stopped at once on `false`; three schedule changes went through as `Enable=false`, the ranges, `Enable=true`. The rest of the router check is #1902.
- **Rechecked after #129 merged (2026-12-03):** regenerated from `f3b61a4`, the file is byte for byte the one checked in.

**`wi_fi_radios.g.dart` carries the scheduled channel check (#2010).**
- **Source:** 0.19.0 output (the app's vendored binary) from linksys/usp_framework `main` @ `fc61b6b`, taken with `git archive upstream/main usp-definitions`. That `main` holds #133 (merged 2026-12-11 as `e1b934e`, linksys/FWDEV#324). Only `wi_fi_radios.g.dart` is taken; the same command writes every other file byte for byte as checked in, and reorders `index.dart`, which is left as it was.
- **What the definition adds:** `wifi/wi_fi_radios.yaml` 1.3.0 adds four read-only, optional leaves on `Device.WiFi.Radio.{i}`: `ChannelLastChange` (uint, seconds on the current primary channel), `ChannelLastSelectionReason` (`Auto_Startup`, `Auto_Refresh`, `Auto_DFS`, `Manual`, `Unknown` on FL-WRT 2.0), `X_LINKSYS_AutoChannelCheckTime` (datetime, `0001-01-01T00:00:00Z` before the first check) and `X_LINKSYS_AutoChannelCheckResult` (`None`, `Changed`, `Kept`, `Failed`). Optional, so a radio without them still reads every other field.
- **Consumer:** `UspWifiDataService` maps them onto `WifiRadioUIModel` (the year-1 time as no time, `ChannelLastChange` as a time against the read's clock), and `AutoChannelStatus` turns them into the Channel Finder page's and card's line per band.
- **Firmware side:** linksys/feed_core#54 (the 02:00 check every 5 days on radios with Auto channel on) and linksys/feed_usp#110 (the leaves), on FW test images `2.0.5.26121310` (M60), `2.0.5.26121311` (M61) and `2.0.5.26121210` (M62).

Make sure that clone's `main` is up to date with `upstream` (`github.com/linksys/usp_framework`), not just with `origin`. Generating from a stale fork `main` silently reproduces the bug #1555 fixed: the fork's `data_elements_network.yaml` was the 2026-08-05 revision and had no `data_elements_network_info.yaml`.

## Update procedure

1. **Codegen binary**
   ```bash
   cd linksys/usp/usp_framework/usp-codegen
   make -f Makefile.standalone clean all
   cp bin/usp-codegen linksys/PrivacyGUI/tools/usp-codegen
   linksys/PrivacyGUI/tools/usp-codegen --version  # verify
   ```

2. **Regenerate `.g.dart`** (bypasses the known `--local` bug in `tools/usp-codegen.sh`, see `doc/usp/issues/usp-codegen-script-issue.md`)
   ```bash
   cd linksys/PrivacyGUI
   ./tools/usp-codegen \
     --definitions-dir linksys/usp/usp_framework/usp-definitions \
     --output-dir lib/generated \
     --language dart \
     --client-import 'package:privacy_gui/core/usp/services/usp_client.dart' \
     --client-class 'UspClient'
   fvm dart format lib/generated
   ```
   Run the format **from the repo root**, on `lib/generated` — not on a temp
   output directory. The style is decided by this package's language version
   (`pubspec.yaml` pins `sdk: ">=3.3.0 <4.0.0"`, below 3.7), so formatting in
   place is a no-op on untouched files; formatting a temp directory resolves to
   the newest language version, switches to the 3.7 "tall" style, and turns a
   3-file change into a 46-file diff of pure noise.

3. **Web client assets** — copy CI's bytes, never a local build.
   `usp-client/pkg/` on `usp_framework` `main` already is CI's output (each
   release vendors it from the producer artifact). A local `wasm-pack build`
   does not reproduce it: measured for #1787, a local `usp_client_bg.wasm` is
   570427 bytes where CI's 0.16.0 is 562086.
   ```bash
   S=<full usp_framework commit on main>
   for f in usp_client.js usp_client_bg.wasm usp_client.d.ts; do
     gh api -H "Accept: application/vnd.github.raw" \
       "repos/linksys/usp_framework/contents/usp-client/pkg/$f?ref=$S" > web/$f
   done
   ```
   Then compare `git hash-object web/<file>` with upstream's blob for each
   file, and `shasum -a 256` with the producer artifact's
   `artifact-manifest.json` (`gh run download <run> -R linksys/usp_framework
   -n usp-client-wasm-<commit>`). The upstream commit to record is that
   manifest's `commit`, the one CI built from, not the merge on `main`.

4. **Update `web/usp-artifacts.json` and the version table above** in the same
   commit as the artifact change. Use the full upstream commit SHA and hashes
   from the producer artifact.

5. **Sanity checks**
   - `python3 tools/usp_boundary/verify_artifacts.py --manifest web/usp-artifacts.json --root .`
   - `python3 tools/usp_boundary/check_boundary.py --dts web/usp_client.d.ts --dart-root lib/core/usp/web --policy tools/usp_boundary/policy.json --root .`
   - `node --test test/web/usp_operate_test.mjs` — the vendored client against the shared error fixture
   - `flutter analyze lib/generated` — no new errors
   - `flutter analyze lib/page lib/core` — no new errors
   - Grep for removed APIs when bumping `usp-client` (e.g. `setOrderedWithOptions` was removed in 0.9.0)
