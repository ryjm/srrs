/-  *seer
/+  *test, ev=seer-evidence
|%
++  fixed-now  ~2026.9.4
++  source
  ^-  context-source
  %*  .  *context-source
    id               %note
    scope            [%capture %capture]
    kind             %note
    label            'Original label'
    locator          'local note'
    active           %.y
    egress           (sy ~[%codex])
    policy-revision  1
  ==
++  request
  ^-  packet-request
  %*  .  *packet-request
    work           [%question ~zod %root %question]
    attempt        1
    scope          [%capture %capture]
    profile        %*(. *assistant-model provider %codex)
    mode           %ask
    objective      'Explain the selected evidence.'
    selections     ~[[%note 0 ~ %.y %.n]]
    max-bytes      32.768
    excerpt-bytes  131.072
  ==
++  field
  |=  [value=json key=@t]
  ^-  json
  ?>  ?=(%o -.value)
  (~(got by p.value) key)
++  published
  (publish-snapshot:ev ~zod fixed-now source 'aéz' %full 'local note' ~ %note *evidence-state)
::  A contract revision changes the provider-bound input and packet identity,
::  even when the request and evidence bytes are otherwise identical.
++  test-prompt-version-binds-packet-identity
  =/  first  published
  =/  sources  (~(put by *(map @tas context-source)) %note source.first)
  =/  built  (build-packet:ev ~zod fixed-now request sources store.first)
  =/  packet  packet.built
  =/  legacy
    (store-packet:ev ~zod fixed-now packet(prompt-version 1) sources store.built)
  =/  current  (packet-projection:ev packet sources store.built 32.768)
  =/  previous  (packet-projection:ev packet.legacy sources store.legacy 32.768)
  ;:  weld
    (expect-eq !>(n+'2') !>((field current 'prompt_version')))
    (expect-eq !>(n+'3') !>((field current 'schema_version')))
    (expect-eq !>(n+'3') !>((field current 'output_schema_version')))
    (expect-eq !>(%.n) !>(=((field current 'packet_ref') (field previous 'packet_ref'))))
    (expect-eq !>(%.n) !>(=((field current 'input_digest') (field previous 'input_digest'))))
    (expect-eq !>(%.n) !>(=((field current 'prompt_digest') (field previous 'prompt_digest'))))
  ==
::  Repeated identical refreshes are distinct immutable observations, but
::  share one scoped body. Archive affects selection, not pinned dispatch.
++  test-refresh-archive-revocation-and-purge
  =/  first  published
  =/  sources  (~(put by *(map @tas context-source)) %note source.first)
  =/  built  (build-packet:ev ~zod fixed-now request sources store.first)
  =/  original  (packet-projection:ev packet.built sources store.built 32.768)
  =/  advanced  source.first(active %.n, generation +(generation.source.first))
  =/  archived-only
    (packet-projection:ev packet.built (~(put by sources) %note advanced) store.built 32.768)
  =/  freshness
    |=  view=json
    =/  rows  (field view 'freshness')
    ?>  ?=(%a -.rows)
    (field (snag 0 p.rows) 'status')
  =/  refreshed
    (publish-snapshot:ev ~zod fixed-now source.first 'aéz' %full 'local note' ~ %note store.built)
  =/  archived  source.refreshed(active %.n, label 'Renamed locator')
  =/  sources  (~(put by sources) %note archived)
  =/  historical  (packet-projection:ev packet.built sources store.refreshed 32.768)
  =/  revoked  (~(put by sources) %note archived(egress ~, policy-revision 2))
  =/  old-id  (need snapshot.source.first)
  =/  old  (~(got by snapshots.store.refreshed) old-id)
  =/  purged
    store.refreshed(snapshots (~(put by snapshots.store.refreshed) old-id old(available %.n)))
  =/  unavailable  (packet-projection:ev packet.built sources purged 32.768)
  ;:  weld
    (expect-eq !>(~) !>(error.first))
    (expect-eq !>(~) !>(blocked.packet.built))
    (expect-eq !>(%.n) !>(=(snapshot.source.first snapshot.source.refreshed)))
    (expect-eq !>(4) !>(stored-bytes.store.refreshed))
    (expect-eq !>(2) !>(snapshot-count.store.refreshed))
    (expect-eq !>(2) !>((~(got by blob-refs.store.refreshed) blob.old)))
    (expect-eq !>(s+'current') !>((freshness original)))
    (expect-eq !>(s+'stale') !>((freshness archived-only)))
    (expect-eq !>((field original 'canonical_prompt')) !>((field archived-only 'canonical_prompt')))
    (expect-eq !>((field original 'canonical_prompt')) !>((field historical 'canonical_prompt')))
    (expect-eq !>(~) !>((packet-egress-error:ev packet.built sources store.refreshed)))
    (expect-eq !>(`%egress-denied) !>((packet-egress-error:ev packet.built revoked store.refreshed)))
    (expect-eq !>([%s 'purged']) !>((field unavailable 'blocked_reason')))
    (expect-eq !>(~) !>((field unavailable 'canonical_prompt')))
    (expect-eq !>(`%purged) !>((validate-citations:ev packet.built ~[[old-id 1 3 'é']] purged)))
  ==
++  test-omitted-snapshot-egress
  ^-  tang
  =/  first  published
  =/  sources  (~(put by *(map @tas context-source)) %note source.first)
  ::  One byte cannot fit the first character of the selected range, é.
  =/  req  %*(. request selections ~[[%note 1 ~ %.y %.n]], excerpt-bytes 1)
  =/  built  (build-packet:ev ~zod fixed-now req sources store.first)
  =/  excluded
    (build-packet:ev ~zod fixed-now req(selections ~[[%note 1 ~ %.n %.n]]) sources store.first)
  =/  revoked  (~(put by sources) %note source.first(egress ~))
  =/  entry  (snag 0 entries.packet.built)
  ;:  weld
    (expect-eq !>([snapshot.source.first 1 1 `%budget-omitted]) !>([snapshot start end reason]:entry))
    (expect-eq !>(~) !>((packet-egress-error:ev packet.built sources store.built)))
    (expect-eq !>(`%egress-denied) !>((packet-egress-error:ev packet.built revoked store.built)))
    (expect-eq !>(~) !>((packet-egress-error:ev packet.excluded revoked store.excluded)))
  ==
::
::  Byte limits must not split a multibyte character. Optional prefix
::  selection is explicit; exactly the same mandatory range must block.
++  test-utf8-selection-and-exact-citations
  =/  first  published
  =/  sources  (~(put by *(map @tas context-source)) %note source.first)
  =/  base-request  request
  =/  limited
    (build-packet:ev ~zod fixed-now base-request(excerpt-bytes 2) sources store.first)
  =/  mandatory
    (build-packet:ev ~zod fixed-now base-request(excerpt-bytes 2, selections ~[[%note 0 ~ %.y %.y]]) sources store.first)
  =/  full  (build-packet:ev ~zod fixed-now request sources store.first)
  =/  id  (need snapshot.source.first)
  ?>  ?=(^ entries.packet.limited)
  ?>  ?=(^ entries.packet.mandatory)
  =/  entry  i.entries.packet.limited
  ;:  weld
    (expect-eq !>(~) !>(blocked.packet.limited))
    (expect-eq !>([0 1 `%budget-omitted]) !>([start.entry end.entry reason.entry]))
    (expect-eq !>(`%budget-exhausted) !>(blocked.packet.mandatory))
    (expect-eq !>(4) !>(end.i.entries.packet.mandatory))
    (expect-eq !>(~) !>((validate-citations:ev packet.full ~[[id 1 3 'é']] store.full)))
    (expect-eq !>(`%invalid-citation-range) !>((validate-citations:ev packet.full ~[[id 1 2 'é']] store.full)))
    (expect-eq !>(`%citation-mismatch) !>((validate-citations:ev packet.full ~[[id 1 3 'e']] store.full)))
    (expect-eq !>(`%unselected-citation) !>((validate-citations:ev packet.limited ~[[id 1 3 'é']] store.limited)))
    (expect-eq !>(`%unselected-citation) !>((validate-citations:ev packet.full ~[[0x0 0 1 'a']] store.full)))
  ==
::  A prefix needs omission metadata that the full excerpt does not.
++  test-complete-excerpt-fits
  ^-  tang
  =/  first  published
  =/  sources  (~(put by *(map @tas context-source)) %note source.first)
  ::  Keep max_bytes the same decimal width in the prompt.
  =/  req  %*(. request max-bytes 8.192)
  =/  roomy  (build-packet:ev ~zod fixed-now req sources store.first)
  =/  limit  prompt-bytes.packet.roomy
  =/  exact  (build-packet:ev ~zod fixed-now req(max-bytes limit) sources store.first)
  =/  short  (build-packet:ev ~zod fixed-now req(max-bytes (dec limit)) sources store.first)
  =/  entry  (snag 0 entries.packet.exact)
  ;:  weld
    (expect-eq !>(~) !>(blocked.packet.exact))
    (expect-eq !>([0 4 ~]) !>([start end reason]:entry))
    (expect-eq !>(limit) !>(prompt-bytes.packet.exact))
    (expect-eq !>(`%budget-omitted) !>(reason:(snag 0 entries.packet.short)))
  ==
++  test-nul-excerpt
  ^-  tang
  =/  saved  (publish-snapshot:ev ~zod fixed-now source 'a\00\00éb' %full '' ~ %note *evidence-state)
  =/  sources  (~(put by *(map @tas context-source)) %note source.saved)
  =/  req  request
  =/  exact  (build-packet:ev ~zod fixed-now req(selections ~[[%note 0 `3 %.y %.y]]) sources store.saved)
  ::  Four bytes stop inside é. Its preceding boundary ends in two NULs.
  =/  limited  (build-packet:ev ~zod fixed-now req(excerpt-bytes 4) sources store.saved)
  =/  entry  (snag 0 entries.packet.limited)
  =/  row  (entry-json:ev entry store.limited %.y)
  =/  offset  req(selections ~[[%note 2 ~ %.y %.n]], excerpt-bytes 1)
  =/  empty  (build-packet:ev ~zod fixed-now offset sources store.saved)
  =/  skipped  (snag 0 entries.packet.empty)
  ;:  weld
    (expect-eq !>(`%invalid-range) !>(blocked.packet.exact))
    (expect-eq !>([0 1 `%budget-omitted]) !>([start end reason]:entry))
    (expect-eq !>([%s 'a']) !>((field row 'text')))
    (expect-eq !>([%n '1']) !>((field row 'included_bytes')))
    (expect-eq !>((omitted-json:ev 6 0 1)) !>((field row 'omitted_ranges')))
    (expect-eq !>([2 2 `%budget-omitted]) !>([start end reason]:skipped))
  ==
::
++  test-nul-snapshot
  ^-  tang
  ::  Every proper nonempty prefix except 'a' ends in NUL.
  =/  text=@t  (cat 3 'a' (lsh [3 4.096] 'z'))
  =/  saved  (publish-snapshot:ev ~zod fixed-now source text %full '' ~ %note *evidence-state)
  =/  id  (need snapshot.source.saved)
  =/  read
    |=  [start=@ud length=@ud]
    (snapshot-projection:ev id start length 2.048 store.saved)
  =/  limited  (read 0 4.098)
  =/  tail  (read 4.096 2)
  ;:  weld
    (expect-eq !>([%s 'invalid']) !>((field (read 0 2) 'status')))
    (expect-eq !>([%s 'ok']) !>((field (read 2 0) 'status')))
    (expect-eq !>([%s '\00z']) !>((field tail 'text')))
    (expect-eq !>([%n '2']) !>((field tail 'included_bytes')))
    (expect-eq !>([%s 'budget-exhausted']) !>((field limited 'status')))
    (expect-eq !>([%s 'a']) !>((field limited 'text')))
    (expect-eq !>([%n '1']) !>((field limited 'included_bytes')))
    (expect-eq !>((range-json:ev 0 1)) !>((field limited 'included_range')))
    (expect-eq !>((omitted-json:ev 4.098 0 1)) !>((field limited 'omitted_ranges')))
  ==
::
++  test-citation-byte-length
  ^-  tang
  =/  first  (publish-snapshot:ev ~zod fixed-now source 'a\00b' %full '' ~ %note *evidence-state)
  =/  id  (need snapshot.source.first)
  =/  sources  (~(put by *(map @tas context-source)) %note source.first)
  =/  built  (build-packet:ev ~zod fixed-now request sources store.first)
  =/  wide=evidence-citation  [id 0 2 'a']
  =/  fixed  (anchor-citations:ev ~[wide] store.built)
  ;:  weld
    (expect-eq !>(`%citation-mismatch) !>((validate-citations:ev packet.built ~[wide] store.built)))
    (expect-eq !>(`%citation-mismatch) !>((validate-citations:ev packet.built ~[[id 1 2 '']] store.built)))
    (expect-eq !>(~[[id 0 1 'a']]) !>(fixed))
    (expect-eq !>(~) !>((validate-citations:ev packet.built fixed store.built)))
  ==
::
::  A model's byte offsets are advisory: a citation is moved to the quoted
::  bytes nearest its claimed start, a quote the body lacks is left alone
::  for validation to reject, and a correct citation is untouched.
++  test-citations-anchor-to-quoted-bytes
  =/  first  published
  =/  id  (need snapshot.source.first)
  =/  sources  (~(put by *(map @tas context-source)) %note source.first)
  =/  refreshed
    (publish-snapshot:ev ~zod fixed-now source.first 'abc abc' %full 'local note' ~ %note store.first)
  =/  twice  (need snapshot.source.refreshed)
  =/  anchored
    (anchor-citations:ev ~[[id 0 1 'é'] [id 9 10 'é'] [id 1 3 'é'] [id 0 1 'q'] [twice 5 9 'abc'] [twice 0 3 'abc']] store.refreshed)
  ;:  weld
    (expect-eq !>([id 1 3 'é']) !>((snag 0 anchored)))
    (expect-eq !>([id 1 3 'é']) !>((snag 1 anchored)))
    (expect-eq !>([id 1 3 'é']) !>((snag 2 anchored)))
    (expect-eq !>([id 0 1 'q']) !>((snag 3 anchored)))
    (expect-eq !>([twice 4 7 'abc']) !>((snag 4 anchored)))
    (expect-eq !>([twice 0 3 'abc']) !>((snag 5 anchored)))
  ==
++  test-complete-snapshot-fits
  ^-  tang
  =/  locator  (crip (reap 1.024 'x'))
  =/  saved  (publish-snapshot:ev ~zod fixed-now source 'é' %full locator ~ %note *evidence-state)
  =/  id  (need snapshot.source.saved)
  =/  roomy  (snapshot-projection:ev id 0 2 8.192 store.saved)
  =/  limit  (met 3 (en:json:html roomy))
  =/  exact  (snapshot-projection:ev id 0 2 limit store.saved)
  =/  short  (snapshot-projection:ev id 0 2 (dec limit) store.saved)
  ;:  weld
    (expect-eq !>([%s 'ok']) !>((field exact 'status')))
    (expect-eq !>([%s 'é']) !>((field exact 'text')))
    (expect-eq !>(limit) !>((met 3 (en:json:html exact))))
    (expect-eq !>([%s 'budget-exhausted']) !>((field short 'status')))
  ==
::  Failed admission must preserve every old snapshot and body reference.
++  test-snapshot-admission-and-bounded-expansion
  =/  first  published
  =/  malformed  (@t 0xc3)
  =/  rejected
    (publish-snapshot:ev ~zod fixed-now source.first malformed %full '' ~ %note store.first)
  ::  The limit counts available snapshots, not the lifetime counter.
  =/  capped
    =/  template  (~(got by snapshots.store.first) (need snapshot.source.first))
    =/  filler=(map @ux evidence-snapshot)
      =/  n=@ud  4.096
      =|  acc=(map @ux evidence-snapshot)
      |-
      ?:  =(0 n)  acc
      $(n (dec n), acc (~(put by acc) `@ux`n template(id `@ux`n)))
    store.first(snapshots (~(uni by snapshots.store.first) filler))
  =/  full
    (publish-snapshot:ev ~zod fixed-now source.first 'new' %full '' ~ %note capped)
  =/  id  (need snapshot.source.first)
  =/  exact  (snapshot-projection:ev id 1 2 2.048 store.first)
  =/  split  (snapshot-projection:ev id 2 1 2.048 store.first)
  =/  small  (snapshot-projection:ev id 0 4 1.024 store.first)
  =/  huge  (bex 4.096)
  =/  bad-start  (snapshot-projection:ev 0x0 huge 1 1.024 store.first)
  =/  bad-length  (snapshot-projection:ev 0x0 0 huge 1.024 store.first)
  ;:  weld
    (expect-eq !>(`%invalid-utf8) !>(error.rejected))
    (expect-eq !>(source.first) !>(source.rejected))
    (expect-eq !>(store.first) !>(store.rejected))
    (expect-eq !>(`%snapshot-limit) !>(error.full))
    (expect-eq !>(capped) !>(store.full))
    (expect-eq !>([%s 'é']) !>((field exact 'text')))
    (expect-eq !>([%s 'invalid']) !>((field split 'status')))
    (expect-eq !>([%s 'invalid']) !>((field bad-start 'status')))
    (expect-eq !>([%s 'invalid']) !>((field bad-length 'status')))
    (expect-eq !>(%.y) !>((lte (met 3 (en:json:html small)) 1.024)))
  ==
--
