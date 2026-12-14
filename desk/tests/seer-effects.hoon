/-  *seer, mcp
/+  *test, effects=seer-effects, codec=seer-json, api=seer-mcp
/=  action-mark  /mar/seer/action
/=  info-mark  /mar/seer/info
/=  stack-mark  /mar/seer/stack
/=  primary-mark  /mar/seer/primary-delta
/=  docket-mark  /mar/docket-0
|%
++  fixed-now  ~2026.9.2
++  stack-key  ^-  entity-key  [%stack ~zod %root %s1]
++  card-key  ^-  entity-key  [%card ~zod %s1 %c1]
++  new-stack
  ^-  state-operation
  [%create-stack %s1 '' 'Stack' '' '' '' '' '']
++  new-card
  ^-  state-operation
  [%create-card %s1 %c1 'A' 'front' 'back' '' '' '']
++  edit-card
  ^-  state-operation
  [%edit-card %s1 %c1 'B' 'new front' 'new back' 'A' 'front' 'back']
++  initial-versions
  ^-  (map entity-key entity-version)
  (my ~[[stack-key [1 1 1 %.y]] [card-key [2 1 1 %.y]]])
++  initial-stacks
  ^-  (map @tas stack)
  =/  ops  ~[new-stack new-card]
  =/  fences  (capture-preconditions:effects ~zod ~ ops)
  candidate:(validate-plan:effects ~zod fixed-now ~ ~ ops fences)
::
++  test-docket-quoted-fields
  ^-  tang
  =/  check
    |=  data=noun:grab:docket-mark
    =/  mark  docket-mark(docket data)
    (expect-eq !>(`data) !>((mole |.((mime:grab:mark mime:grow:mark)))))
  =/  site=noun:grab:docket-mark
    [%1 'Reader\'s deck' 'Line\0aTwo' 0x123 [%site /apps/seer] ~ [1 2 3] 'https://example.org' 'MIT']
  ;:  weld
    (check site)
    (check site(title 'A\\41', info 'Cards'))
    (check site(title 'Deck', info 'Cards', href [%glob %base 0v1 %http 'https://example.org/a\'b']))
  ==
::
++  test-stack-info-date-overflow
  ^-  tang
  =/  info=stack-info  [~nec 'Deck' %deck %none ~2024.2.29 ~2024.3.1..12.34.56..abcd]
  =/  mark  info-mark(stak info)
  =/  read
    |=  [created=@t modified=@t]
    =/  dates  ~[(cat 3 'date-created: ' created) (cat 3 'last-modified: ' modified)]
    (mole |.((txt:grab:mark (weld (scag 4 txt:grow:mark) dates))))
  ;:  weld
    (expect-eq !>(`info) !>((read '~2024.02.29' '~2024.3.1..12.34.56..abcd.0000')))
    (expect-eq !>(~) !>((read '~2023.2.29' '~2024.3.1')))
    (expect-eq !>(~) !>((read '~2024.2.29' '~2024.3.1..25.00.00')))
  ==
::
++  test-stack-info-edit-permissions
  ^-  tang
  =/  check
    |=  permission=edit-config
    =/  info=stack-info  [~zod 'Stack' %s1 permission fixed-now fixed-now]
    =/  mark  info-mark(stak info)
    (expect-eq !>(`info) !>((mole |.((txt:grab:mark txt:grow:mark)))))
  ;:  weld
    (check %none)
    (check %item)
    (check %all)
  ==
::
++  test-stack-info-multiline-title
  ^-  tang
  =/  check
    |=  title=@t
    =/  info=stack-info  [~nec title %deck %none fixed-now fixed-now]
    =/  mark  info-mark(stak info)
    ;:  weld
      (expect-eq !>(`info) !>((mole |.((txt:grab:mark txt:grow:mark)))))
      (expect-eq !>(`info) !>((mole |.((mime:grab:mark mime:grow:mark)))))
    ==
  ;:  weld
    (check 'Ordinary')
    (check 'Café\00\0a\0aSecond line\0a')
    (check 'Title\0afilename: other\0aallow-edit: all\0adate-created: ~2025.1.1\0alast-modified: ~2025.1.2')
  ==
::
++  test-stack-info-mime-length
  ^-  tang
  =/  info=stack-info  [~nec 'Café\09Deck' %deck %item ~1969.12.31 ~2100.1.1]
  =/  mark  info-mark(stak info)
  =/  [kind=mite size=@ bytes=@]  mime:grow:mark
  =/  read
    |=  len=@
    (mole |.((mime:grab:mark kind len bytes)))
  ;:  weld
    (expect-eq !>(`info) !>((read size)))
    (expect-eq !>(~) !>((read (dec size))))
    (expect-eq !>(~) !>((read +(size))))
  ==
::
++  test-stack-info-trailing-fields
  ^-  tang
  =/  info=stack-info  [~nec 'Deck' %deck %none fixed-now fixed-now]
  =/  mark  info-mark(stak info)
  =/  lines  (snoc txt:grow:mark 'allow-edit: all')
  =/  bytes  (of-wain:format lines)
  ;:  weld
    (expect-eq !>(`info) !>((mole |.((txt:grab:mark txt:grow:mark)))))
    (expect-eq !>(~) !>((mole |.((txt:grab:mark lines)))))
    (expect-eq !>(~) !>((mole |.((mime:grab:mark /text/x-seer-info (met 3 bytes) bytes)))))
  ==
::
++  json-field
  |=  [value=json key=@t]
  ^-  json
  ?>  ?=(%o -.value)
  (~(got by p.value) key)
::
++  test-stack-member-json
  ^-  tang
  =/  deck  (~(got by initial-stacks) %s1)
  =.  contributors.deck  [%white (silt ~[~nec])]
  =.  subscribers.deck  (silt ~[~bud])
  =/  snapshot  stack-mark(stack deck)
  =/  delta  primary-mark(del [%update-stack ~zod deck])
  =/  update  (json-field (json-field json:grow:delta 'update-stack') '~zod')
  =/  check
    |=  value=json
    =/  who  (json-field (json-field value 'contributors') 'who')
    =/  subs  (json-field value 'subscribers')
    ;:  weld
      (expect-eq !>([%a ~[s+'nec']]) !>(who))
      (expect-eq !>([%a ~[s+'bud']]) !>(subs))
      (expect-eq !>('["nec"]') !>((en:json:html who)))
      (expect-eq !>('["bud"]') !>((en:json:html subs)))
    ==
  (weld (check json:grow:snapshot) (check (json-field update 's1')))
::
++  recorded-receipt
  ^-  operation-receipt
  =/  receipt  *operation-receipt
  %=  receipt
    epoch       fixed-now
    id          'edit-1'
    digest      0x1234
    submission  0xabcd
    action      %apply-change
    status      %ok
    reason      %ok
    effect      %committed
    authority   %operator
    plan        `0x5678
    before      (capture-preconditions:effects ~zod initial-versions ~[edit-card])
    after       (capture-preconditions:effects ~zod (~(put by initial-versions) card-key [2 2 1 %.y]) ~[edit-card])
    revision    3
    at          fixed-now
  ==
::
++  receipt-control
  ^-  agent-state
  =/  control  *agent-state
  %=  control
    epoch          fixed-now
    receipts       (my ~[[[fixed-now 'edit-1'] recorded-receipt]])
    receipt-count  1
    revision       3
  ==
::
++  receipt-omission-count
  |=  [value=json field=@t]
  ^-  @ud
  =/  omissions  (json-field value 'omissions')
  ?>  ?=(%a -.omissions)
  =/  matching
    %+  skim  p.omissions
    |=(row=json =([%s field] (json-field row 'field')))
  ?~  matching  0
  =/  count  (json-field i.matching 'count')
  ?>  ?=(%n -.count)
  (need (slaw %ud p.count))
::
++  test-mcp-scope-selectors
  ^-  tang
  =/  note=(map @t argument:tool:mcp)
    %-  my
    :~  ['scope_type' %string 'capture']
        ['scope_id' %string 'job']
        ['context_id' %string 'note']
        ['kind' %string 'note']
        ['label' %string 'Source']
        ['content' %string 'Text']
    ==
  =/  query=(map @t argument:tool:mcp)
    %-  my
    :~  ['scope_type' %string 'change']
        ['scope_id' %string 'job']
        ['objective' %string 'Learn']
        ['provider' %string 'codex']
    ==
  =/  attach
    |=  args=(map @t argument:tool:mcp)
    (mole |.((mutation-action:api %add-context-source ~zod args ~)))
  =/  lookup
    |=  args=(map @t argument:tool:mcp)
    (mole |.((inspection-path:api %learning ~zod args)))
  =/  stack  (~(put by note) 'scope_type' [%string 'stack'])
  =.  stack  (~(put by stack) 'owner' [%string '~nec'])
  =/  card  (need (attach (~(put by stack) 'card_id' [%string 'c1'])))
  ?>  ?=(%add-context-source -.card)
  ;:  weld
    (expect-eq !>([%stack ~nec %job `%c1]) !>(scope.card))
    (expect-eq !>(%.y) !>(?=(^ (attach note))))
    (expect-eq !>(%.y) !>(?=(^ (lookup query))))
    (expect-eq !>(~) !>((attach (~(put by note) 'owner' [%string '~nec']))))
    (expect-eq !>(~) !>((attach (~(put by note) 'card_id' [%string 'c1']))))
    (expect-eq !>(~) !>((lookup (~(put by query) 'owner' [%string '~nec']))))
    (expect-eq !>(~) !>((lookup (~(put by query) 'card_id' [%string 'c1']))))
  ==
::
++  test-stage-card-requires-packet
  ^-  tang
  =/  tool  (guard-tool:api stage-card-tool:api)
  =/  args=(map @t argument:tool:mcp)
    %-  my
    :~  ['schema_version' %number 3]
        ['idempotency_epoch' %string (scot %da fixed-now)]
        ['operation_id' %string 'stage']
        ['capture_id' %string 'draft']
        ['proposal_id' %string 'first']
        ['stack_id' %string 's1']
        ['card_id' %string 'c1']
        ['title' %string 'Card']
        ['front' %string 'Question']
        ['back' %string 'Answer']
        ['rationale' %string 'Reason']
        ['source' %string 'Note']
        ['created_by' %string 'Owner']
        ['objective' %string 'Goal']
        ['claim' %string 'Claim']
        ['why_new' %string 'New']
        ['caveat' %string '']
        ['citations' %string '[]']
        ['preconditions' %string '[]']
    ==
  =/  prepared  (~(put by args) 'packet_ref' [%string '0x1234'])
  ;:  weld
    (expect-eq !>(%.y) !>(?=(^ (tool-call-error:api tool args))))
    (expect-eq !>(~) !>((tool-call-error:api tool prepared)))
  ==
::
++  test-mcp-packet-bounds
  ^-  tang
  =/  capture=(map @t argument:tool:mcp)
    (my ~[['capture_id' %string 'cap'] ['selections' %string '[]']])
  =/  question=(map @t argument:tool:mcp)
    %-  my
    :~  ['question_id' %string 'ask']
        ['owner' %string '~zod']
        ['stack_id' %string 's1']
        ['card_id' %string 'c1']
        ['prompt' %string 'Explain']
        ['selections' %string '[]']
    ==
  =/  profile  *assistant-model
  =/  defaults  (mutation-action:api %prepare-capture ~zod capture `profile)
  ?>  ?=(%prepare-capture -.defaults)
  =/  admitted
    |=  [key=@t value=argument:tool:mcp]
    =/  prepare  (~(put by capture) key value)
    =/  ask  (~(put by question) key value)
    =/  first  (mole |.((mutation-action:api %prepare-capture ~zod prepare `profile)))
    =/  second  (mole |.((mutation-action:api %ask-card ~zod ask `profile)))
    [?=(^ first) ?=(^ second)]
  ;:  weld
    (expect-eq !>([131.072 32.768]) !>([max-bytes.defaults excerpt-bytes.defaults]))
    (expect-eq !>([%.y %.y]) !>((admitted 'max_bytes' %string '1024')))
    (expect-eq !>([%.y %.y]) !>((admitted 'excerpt_bytes' %string '1')))
    (expect-eq !>([%.n %.n]) !>((admitted 'max_bytes' %string '1023')))
    (expect-eq !>([%.n %.n]) !>((admitted 'excerpt_bytes' %string '0')))
    (expect-eq !>([%.n %.n]) !>((admitted 'max_bytes' %number 1.024)))
    (expect-eq !>([%.n %.n]) !>((admitted 'excerpt_bytes' %string '131073')))
    (expect-eq !>([%.y %.y]) !>((admitted 'selections' %string '[{"source_id":"note","start":0,"end":131072,"include":true,"mandatory":false}]')))
    (expect-eq !>([%.n %.n]) !>((admitted 'selections' %string '[{"source_id":"note","start":131073,"end":null,"include":true,"mandatory":false}]')))
    (expect-eq !>([%.n %.n]) !>((admitted 'selections' %string '[{"source_id":"note","start":0,"end":131073,"include":true,"mandatory":false}]')))
  ==
::
++  test-ordered-stack-and-cards
  ^-  tang
  =/  ops  ~[new-stack new-card]
  =/  fences  (capture-preconditions:effects ~zod ~ ops)
  =/  result  (validate-plan:effects ~zod fixed-now ~ ~ ops fences)
  =/  parent  (~(got by candidate.result) %s1)
  =/  card  (~(got by items.parent) %c1)
  ;:  weld
    (expect-eq !>(%ok) !>(status.result))
    (expect-eq !>('front') !>((clean-body:effects front.content.card)))
    (expect-eq !>(card) !>((~(got by review-items.parent) %c1)))
    (expect-eq !>(~) !>(last-review.card))
    (expect-eq !>((silt ~[stack-key card-key])) !>((silt affected.result)))
  ==
::
++  test-literal-card-markers
  ^-  tang
  =/  create  %*(. new-card title 'A ;> B', front 'x;>y', back 'a ;> b')
  =/  ops  ~[new-stack create]
  =/  result  (validate-plan:effects ~zod fixed-now ~ ~ ops (capture-preconditions:effects ~zod ~ ops))
  =/  card  (~(got by items:(~(got by candidate.result) %s1)) %c1)
  =/  edited  (edit-item:effects ~zod fixed-now card 'New' 'alpha;>beta' 'tail;>')
  =/  copied  (edit-item:effects ~zod fixed-now edited 'Copy' front.content.edited back.content.edited)
  ;:  weld
    (expect-eq !>(['A ;> B' 'x;>y' 'a ;> b']) !>((item-text:effects card)))
    (expect-eq !>('x;>y') !>(snippet.content.card))
    (expect-eq !>(['New' 'alpha;>beta' 'tail;>']) !>((item-text:effects edited)))
    (expect-eq !>(['Copy' 'alpha;>beta' 'tail;>']) !>((item-text:effects copied)))
  ==
::
++  test-card-line-end-bytes
  ^-  tang
  =/  text=@t  'café\00\0anext\00\00\0aline'
  =/  ops  ~[new-stack %*(. new-card front text)]
  =/  fences  (capture-preconditions:effects ~zod ~ ops)
  =/  result  (validate-plan:effects ~zod fixed-now ~ ~ ops fences)
  =/  card  (~(got by items:(~(got by candidate.result) %s1)) %c1)
  =/  edited  (edit-item:effects ~zod fixed-now card 'B' 'question' text)
  ;:  weld
    (expect-eq !>(['A' text 'back']) !>((item-text:effects card)))
    (expect-eq !>(['B' 'question' text]) !>((item-text:effects edited)))
  ==
::
++  test-failed-intermediate-is-atomic
  ^-  tang
  =/  bad  %*(. new-card stack %missing)
  =/  ops  ~[new-stack new-card bad]
  =/  fences  (capture-preconditions:effects ~zod ~ ops)
  =/  result  (validate-plan:effects ~zod fixed-now ~ ~ ops fences)
  ;:  weld
    (expect-eq !>(%missing-stack) !>(reason.result))
    (expect-eq !>(*(map @tas stack)) !>(candidate.result))
    (expect-eq !>(~) !>(affected.result))
    (expect-eq !>(~) !>(diffs.result))
  ==
::
++  test-content-aba-conflicts
  ^-  tang
  ::  Content has returned to A, but two intervening edits advanced its fence.
  =/  ops  ~[edit-card]
  =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
  =/  versions  (~(put by initial-versions) card-key [2 3 1 %.y])
  =/  result  (validate-plan:effects ~zod fixed-now initial-stacks versions ops fences)
  ;:  weld
    (expect-eq !>(%stale-precondition) !>(reason.result))
    (expect-eq !>(initial-stacks) !>(candidate.result))
    (expect-eq !>(~) !>(diffs.result))
  ==
::
++  test-recreated-incarnation-conflicts
  ^-  tang
  =/  ops  ~[edit-card]
  =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
  =/  versions  (~(put by initial-versions) card-key [3 1 1 %.y])
  =/  result  (validate-plan:effects ~zod fixed-now initial-stacks versions ops fences)
  ;:  weld
    (expect-eq !>(%stale-precondition) !>(reason.result))
    (expect-eq !>(initial-stacks) !>(candidate.result))
  ==
::
++  test-negative-incarnation-conflicts
  ^-  tang
  ::  Absent -> created -> deleted must not satisfy the original absence.
  =/  ops  ~[new-stack new-card]
  =/  fences  (capture-preconditions:effects ~zod ~ ops)
  =/  versions  (my ~[[stack-key [1 3 3 %.n]]])
  =/  result  (validate-plan:effects ~zod fixed-now ~ versions ops fences)
  ;:  weld
    (expect-eq !>(%stale-precondition) !>(reason.result))
    (expect-eq !>(*(map @tas stack)) !>(candidate.result))
  ==
::
++  test-grade-survives-editorial-change
  ^-  tang
  =/  ops  ~[edit-card]
  =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
  =/  parent  (~(got by initial-stacks) %s1)
  =/  old  (~(got by items.parent) %c1)
  =.  old  old(learn [.2.7 ~d4 3], last-review `fixed-now)
  =.  parent  parent(items (~(put by items.parent) %c1 old), review-items ~)
  =/  stacks  (~(put by initial-stacks) %s1 parent)
  =/  versions  (~(put by initial-versions) card-key [2 1 9 %.y])
  =.  versions  (~(put by versions) stack-key [1 1 9 %.y])
  =/  later=@da  (add fixed-now ~h1)
  =/  result  (validate-plan:effects ~zod later stacks versions ops fences)
  =/  after  (~(got by candidate.result) %s1)
  =/  card  (~(got by items.after) %c1)
  ;:  weld
    (expect-eq !>(%ok) !>(status.result))
    (expect-eq !>('B') !>(title.content.card))
    (expect-eq !>(learn.old) !>(learn.card))
    (expect-eq !>(last-review.old) !>(last-review.card))
    (expect-eq !>(~) !>(review-items.after))
    (expect-eq !>(later) !>(last-edit.content.card))
  ==
::
++  test-queue-requires-review-fence
  ^-  tang
  =/  op=state-operation
    [%queue-card %s1 %c1 '' '' '' 'A' 'front' 'back']
  =/  ops  ~[op]
  =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
  =/  versions  (~(put by initial-versions) card-key [2 1 2 %.y])
  =/  result  (validate-plan:effects ~zod fixed-now initial-stacks versions ops fences)
  ;:  weld
    (expect-eq !>(%stale-precondition) !>(reason.result))
    (expect-eq !>(initial-stacks) !>(candidate.result))
  ==
::
++  test-plan-refuses-taken-review-slots
  ^-  tang
  =/  parent  (~(got by initial-stacks) %s1)
  =/  card  (~(got by items.parent) %c1)
  ::  The first slot holds a publisher's card, the second a different local card.
  =/  slots=items  (my ~[[%c1 card(author.content ~nec)] [%c2 card]])
  =/  stacks  (~(put by initial-stacks) %s1 parent(review-items slots))
  =/  check
    |=  op=state-operation
    =/  ops=(list state-operation)
      ~[[%rename-stack %s1 '' 'Renamed' '' '' 'Stack' '' ''] op]
    =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
    =/  result  (validate-plan:effects ~zod fixed-now stacks initial-versions ops fences)
    ;:  weld
      (expect-eq !>([%conflict %review-slot-taken]) !>([status.result reason.result]))
      (expect-eq !>(%.y) !>(=(stacks candidate.result)))
      (expect-eq !>(%.y) !>(=(~ diffs.result)))
    ==
  ;:  weld
    (check %*(. new-card card %c2))
    (check edit-card)
    (check [%queue-card %s1 %c1 '' '' '' 'A' 'front' 'back'])
    (check [%delete-card %s1 %c1 '' '' '' 'A' 'front' 'back'])
  ==
::
++  test-duplicate-target-and-missing-fence
  ^-  tang
  =/  ops  ~[edit-card edit-card]
  =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
  =/  duplicate  (validate-plan:effects ~zod fixed-now initial-stacks initial-versions ops fences)
  =/  missing  (validate-plan:effects ~zod fixed-now initial-stacks initial-versions ~[edit-card] ~)
  ?>  ?=(^ fences)
  =/  repeated  (validate-plan:effects ~zod fixed-now initial-stacks initial-versions ~[edit-card] [i.fences fences])
  ;:  weld
    (expect-eq !>(%ambiguous-operations) !>(reason.duplicate))
    (expect-eq !>(%missing-precondition) !>(reason.missing))
    (expect-eq !>(%duplicate-precondition) !>(reason.repeated))
    (expect-eq !>(initial-stacks) !>(candidate.duplicate))
    (expect-eq !>(initial-stacks) !>(candidate.missing))
    (expect-eq !>(initial-stacks) !>(candidate.repeated))
  ==
::
++  test-stack-deletion-discloses-cascade
  ^-  tang
  =/  op=state-operation
    [%delete-stack %s1 '' '' '' '' 'Stack' '' '']
  =/  ops  ~[op]
  =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
  =/  result  (validate-plan:effects ~zod fixed-now initial-stacks initial-versions ops fences)
  =/  children
    %+  skim  diffs.result
    |=(diff=plan-diff =(%delete-card kind.operation.diff))
  ?>  ?=(^ children)
  =/  child  i.children
  ;:  weld
    (expect-eq !>(%ok) !>(status.result))
    (expect-eq !>(*(map @tas stack)) !>(candidate.result))
    (expect-eq !>((silt ~[stack-key card-key])) !>((silt affected.result)))
    (expect-eq !>(`['A' 'front' 'back']) !>(before.child))
    (expect-eq !>(~) !>(after.child))
    (expect-eq !>(%removed) !>(review-effect.child))
  ==
::
++  test-preview-omissions-keep-proof
  ^-  tang
  =/  long=@t  (crip (reap 2.048 'x'))
  =/  ops  ~[new-stack %*(. new-card front long)]
  =/  fences  (capture-preconditions:effects ~zod ~ ops)
  =/  result  (validate-plan:effects ~zod fixed-now ~ ~ ops fences)
  =/  projection  (preview-json:effects result 1.024)
  ;:  weld
    (expect-eq !>(%.y) !>((lte (met 3 (en:json:html projection)) 1.024)))
    (expect-eq !>([%b %.n]) !>((json-field projection 'complete')))
    (expect-eq !>([%s 'limit-exceeded']) !>((json-field projection 'status')))
    (expect-eq !>([%s (scot %ux digest.result)]) !>((json-field projection 'digest')))
    (expect-eq !>(%.n) !>(=([%n '0'] (json-field projection 'omitted_diffs'))))
  ==
::
++  test-unused-fields-cannot-hide-an-operation
  ^-  tang
  =/  op=state-operation
    [%queue-card %s1 %c1 '' 'silently ignored edit' '' 'A' 'front' 'back']
  =/  ops  ~[op]
  =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
  =/  result  (validate-plan:effects ~zod fixed-now initial-stacks initial-versions ops fences)
  ;:  weld
    (expect-eq !>(%invalid) !>(status.result))
    (expect-eq !>(%operation-shape) !>(reason.result))
    (expect-eq !>(initial-stacks) !>(candidate.result))
    (expect-eq !>(~) !>(affected.result))
    (expect-eq !>(~) !>(diffs.result))
  ==
::
++  test-invalid-target-and-utf8-are-atomic
  ^-  tang
  =/  malformed  %*(. new-card card 'bad/id')
  =/  invalid-text  %*(. new-card front (@t 0xc0))
  =/  malformed-ops  ~[new-stack malformed]
  =/  invalid-ops  ~[new-stack invalid-text]
  =/  target
    (validate-plan:effects ~zod fixed-now ~ ~ malformed-ops (capture-preconditions:effects ~zod ~ malformed-ops))
  =/  text
    (validate-plan:effects ~zod fixed-now ~ ~ invalid-ops (capture-preconditions:effects ~zod ~ invalid-ops))
  ;:  weld
    (expect-eq !>(%operation-shape) !>(reason.target))
    (expect-eq !>(%operation-shape) !>(reason.text))
    (expect-eq !>(*(map @tas stack)) !>(candidate.target))
    (expect-eq !>(*(map @tas stack)) !>(candidate.text))
    (expect-eq !>(~) !>(diffs.target))
    (expect-eq !>(~) !>(diffs.text))
  ==
::
++  test-required-content-domain-cannot-be-weakened
  ^-  tang
  =/  ops  ~[edit-card]
  =/  fences
    %+  turn  (capture-preconditions:effects ~zod initial-versions ops)
    |=(fence=entity-precondition fence(content %.n))
  =/  result  (validate-plan:effects ~zod fixed-now initial-stacks initial-versions ops fences)
  ;:  weld
    (expect-eq !>(%precondition-domain) !>(reason.result))
    (expect-eq !>(initial-stacks) !>(candidate.result))
    (expect-eq !>(~) !>(diffs.result))
  ==
::
++  test-unversioned-content-is-not-a-negative-observation
  ^-  tang
  =/  versions  (~(del by initial-versions) card-key)
  =/  ops  ~[edit-card]
  =/  fences  (capture-preconditions:effects ~zod versions ops)
  =/  result  (validate-plan:effects ~zod fixed-now initial-stacks versions ops fences)
  ;:  weld
    (expect-eq !>(%unversioned-entity) !>(reason.result))
    (expect-eq !>(initial-stacks) !>(candidate.result))
    (expect-eq !>(~) !>(diffs.result))
  ==
::
++  test-cascade-admission-boundary
  ^-  tang
  =/  parent  (~(got by initial-stacks) %s1)
  =/  card  (~(got by items.parent) %c1)
  =/  cards=(map @tas item)
    =/  index=@ud  1
    =|  out=(map @tas item)
    |-
    ?:  (gth index 256)  out
    =/  id=@tas  (cat 3 'c' (scot %ud index))
    $(index +(index), out (~(put by out) id card(name id, content content.card(filename id))))
  =/  over  (~(put by initial-stacks) %s1 parent(items cards, review-items cards))
  =/  bounded  (~(del by cards) %c256)
  =/  under  (~(put by initial-stacks) %s1 parent(items bounded, review-items bounded))
  =/  op=state-operation  [%delete-stack %s1 '' '' '' '' 'Stack' '' '']
  =/  ops  ~[op]
  =/  fences  (capture-preconditions:effects ~zod initial-versions ops)
  =/  rejected  (validate-plan:effects ~zod fixed-now over initial-versions ops fences)
  =/  admitted  (validate-plan:effects ~zod fixed-now under initial-versions ops fences)
  ;:  weld
    (expect-eq !>(%affected-limit) !>(reason.rejected))
    (expect-eq !>(%budget-exhausted) !>(status.rejected))
    (expect-eq !>(over) !>(candidate.rejected))
    (expect-eq !>(~) !>(affected.rejected))
    (expect-eq !>(~) !>(diffs.rejected))
    (expect-eq !>(%ok) !>(status.admitted))
    (expect-eq !>(256) !>((lent affected.admitted)))
    (expect-eq !>(*(map @tas stack)) !>(candidate.admitted))
  ==
::
++  test-proposal-never-creates-or-rebases-stack
  ^-  tang
  =/  draft  *proposal
  =.  draft  draft(stack %s1, card %c2, title 'New', front 'question', back 'answer')
  =/  ops  (proposal-operations:effects draft)
  =.  draft  draft(preconditions (capture-preconditions:effects ~zod initial-versions ops))
  =/  admitted  (proposal-preview:effects ~zod fixed-now initial-stacks initial-versions draft)
  =/  replacement  (~(put by initial-versions) stack-key [9 1 1 %.y])
  =/  stale  (proposal-preview:effects ~zod fixed-now initial-stacks replacement draft)
  =.  draft  draft(preconditions (capture-preconditions:effects ~zod ~ ops))
  =/  absent  (proposal-preview:effects ~zod fixed-now ~ ~ draft)
  ;:  weld
    (expect-eq !>(%ok) !>(status.admitted))
    (expect-eq !>(%stale-precondition) !>(reason.stale))
    (expect-eq !>(initial-stacks) !>(candidate.stale))
    (expect-eq !>(%missing-stack) !>(reason.absent))
    (expect-eq !>(*(map @tas stack)) !>(candidate.absent))
    (expect-eq !>(~) !>(diffs.absent))
  ==
::
++  test-json-action-ships
  ^-  tang
  =/  check
    |=  [act=action data=json]
    =/  envelope
      %-  pairs:enjs:format
      :~  ['schema_version' n+'3']
          ['idempotency_epoch' s+(scot %da fixed-now)]
          ['operation_id' s+'card']
          ['payload' data]
      ==
    =/  got  (mole |.((json:grab:action-mark envelope)))
    =/  actual  (bind got |=(cmd=command [payload.cmd digest.cmd]))
    (expect-eq !>(`[act (shax (jam act))]) !>(actual))
  =/  raise=action  [%raise-item ~nec %s1 %c1]
  =/  perm=perm-config  [[%white (silt ~[[%.y ~nec] [%.y ~bud]])] [%black ~]]
  =/  fields=(list [@t json])
    :~  who+s+'~zod'
        stak+s+'s1'
        name+s+'c1'
        title+s+'A'
        perm+(need (de:json:html '{"read":{"mod":"white","who":["~nec","bud"]},"write":{"mod":"black","who":[]}}'))
        front+s+'front'
        back+s+'back'
    ==
  ;:  weld
    (check raise (need (de:json:html '{"raise-item":{"who":"~nec","stak":"s1","item":"c1"}}')))
    (check raise (need (de:json:html '{"raise-item":{"who":"nec","stak":"s1","item":"c1"}}')))
    %+  check  [%edit-item ~zod %s1 %c1 'A' perm 'front' 'back']
    (frond:enjs:format 'edit-item' (pairs:enjs:format fields))
    %+  check  [%new-item ~zod ~zod %s1 %c1 'A' perm 'front' 'back']
    (frond:enjs:format 'new-item' (pairs:enjs:format [stack-owner+s+'~zod' fields]))
  ==
::
++  test-json-operation-identity
  ^-  tang
  =/  decode
    |=  id=@t
    =/  envelope
      %-  pairs:enjs:format
      :~  ['schema_version' n+'3']
          ['idempotency_epoch' s+(scot %da fixed-now)]
          ['operation_id' s+id]
          ['payload' (need (de:json:html '{"delete-item":{"stak":"s1","item":"c1"}}'))]
      ==
    =/  got  (mole |.((json:grab:action-mark envelope)))
    (bind got |=(cmd=command operation.cmd))
  =/  full  (cat 3 (rep 3 (reap 126 'a')) 'é')
  ;:  weld
    (expect-eq !>(`full) !>((decode full)))
    (expect-eq !>(~) !>((decode (cat 3 full 'x'))))
    (expect-eq !>(~) !>((decode '')))
    (expect-eq !>(~) !>((decode (@t 0xc3))))
  ==
::
++  test-json-command-schema
  ^-  tang
  =/  decode
    |=  version=json
    ^-  (unit command)
    =/  envelope
      %-  pairs:enjs:format
      :~  ['schema_version' version]
          ['idempotency_epoch' s+(scot %da fixed-now)]
          ['operation_id' s+'remove']
          ['payload' (need (de:json:html '{"delete-item":{"stak":"s1","item":"c1"}}'))]
      ==
    (mole |.((json-to-command:codec envelope)))
  =/  current  (decode n+'3')
  ;:  weld
    (expect-eq !>(~) !>((decode n+'2')))
    (expect-eq !>(~) !>((decode s+'3')))
    (expect-eq !>(`[%delete-item %s1 %c1]) !>((bind current |=(cmd=command payload.cmd))))
  ==
::
++  test-receipt-replay-and-conflicting-digest
  ^-  tang
  =/  recorded  recorded-receipt
  =/  replay  (operation-receipt-at:effects receipt-control fixed-now 'edit-1' `0x1234)
  =/  conflict  (operation-receipt-at:effects receipt-control fixed-now 'edit-1' `0x9999)
  ;:  weld
    (expect-eq !>(recorded-receipt) !>(replay))
    (expect-eq !>(%conflict) !>(status.conflict))
    (expect-eq !>(%none) !>(effect.conflict))
    (expect-eq !>(digest.recorded) !>(digest.conflict))
    (expect-eq !>(submission.recorded) !>(submission.conflict))
    (expect-eq !>(~) !>(before.conflict))
    (expect-eq !>(~) !>(after.conflict))
  ==
::
++  test-receipt-missing-full-and-retired
  ^-  tang
  =/  control  receipt-control
  =/  missing  (operation-receipt-at:effects receipt-control fixed-now 'missing' `0x5555)
  =/  full  (operation-receipt-at:effects control(receipt-count 4.096) fixed-now 'missing' `0x5555)
  =/  actions  (json-field (receipt-json:effects full 32.768) 'legal_next_actions')
  ?>  ?=(%a -.actions)
  =/  next  (add fixed-now ~s1)
  =/  retired  control(epoch next)
  =/  expired  (operation-receipt-at:effects retired fixed-now 'edit-1' `0x1234)
  =/  unknown  (operation-receipt-at:effects receipt-control next 'missing' `0x5555)
  =/  ack  recorded-receipt
  =.  action.ack  %retire-operation-epoch
  =.  retired  retired(receipts (my ~[[[fixed-now 'edit-1'] ack]]))
  =/  acknowledged  (operation-receipt-at:effects retired fixed-now 'edit-1' `0x1234)
  ;:  weld
    (expect-eq !>(%outcome-unknown) !>(status.missing))
    (expect-eq !>(%unknown) !>(effect.missing))
    (expect-eq !>(%budget-exhausted) !>(status.full))
    (expect-eq !>(%none) !>(effect.full))
    (expect-eq !>(%.y) !>((lien p.actions |=(a=json =([%s '/apps/seer/settings'] a)))))
    (expect-eq !>(%.n) !>((lien p.actions |=(a=json =([%s 'seer/retire-operation-epoch'] a)))))
    (expect-eq !>(%replay-expired) !>(status.expired))
    (expect-eq !>(%replay-expired) !>(status.unknown))
    (expect-eq !>(ack) !>(acknowledged))
  ==
::
++  test-receipt-bounds-preserve-reconciliation-proof
  ^-  tang
  =/  fence=entity-precondition  [card-key `[2 1 1 %.y] %.y %.y]
  =/  fences
    %+  turn  (gulf 1 32)
    |=  index=@ud
    =/  id=@tas  (cat 3 'c' (scot %ud index))
    fence(key key.fence(id id))
  =/  id=@t  (rap 3 (reap 32 'é\22\5c'))
  =/  receipt  recorded-receipt
  =.  receipt  receipt(id id, before fences, after fences)
  =/  projection  (receipt-json:effects receipt 4.096)
  =/  before  (json-field projection 'before')
  =/  after  (json-field projection 'after')
  ?>  ?&(?=(%a -.before) ?=(%a -.after))
  ;:  weld
    (expect-eq !>(%.y) !>((lte (met 3 (en:json:html projection)) 4.096)))
    (expect-eq !>([%b %.n]) !>((json-field projection 'complete')))
    (expect-eq !>([%s 'ok']) !>((json-field projection 'status')))
    (expect-eq !>([%s id]) !>((json-field projection 'operation_id')))
    (expect-eq !>([%s (scot %da epoch.receipt)]) !>((json-field projection 'idempotency_epoch')))
    (expect-eq !>([%s (scot %ux digest.receipt)]) !>((json-field projection 'payload_digest')))
    (expect-eq !>([%s (scot %ux submission.receipt)]) !>((json-field projection 'submission')))
    (expect-eq !>(32) !>((add (lent p.before) (receipt-omission-count projection 'before'))))
    (expect-eq !>(32) !>((add (lent p.after) (receipt-omission-count projection 'after'))))
    (expect-eq !>([%b %.n]) !>((json-field projection 'retry_authorized')))
  ==
::
++  test-receipt-complete-and-invalid-budget
  ^-  tang
  =/  full  (receipt-json:effects recorded-receipt 32.768)
  =/  invalid  (receipt-json:effects recorded-receipt 1.024)
  ;:  weld
    (expect-eq !>([%b %.y]) !>((json-field full 'complete')))
    (expect-eq !>([%a ~]) !>((json-field full 'omissions')))
    (expect-eq !>([%s 'invalid']) !>((json-field invalid 'status')))
    (expect-eq !>([%b %.n]) !>((json-field invalid 'complete')))
    (expect-eq !>([%b %.n]) !>((json-field invalid 'retry_authorized')))
  ==
--
