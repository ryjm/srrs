/-  *seer
/+  seer, ev=seer-evidence, effects=seer-effects, memory=seer-learning, cloze=seer-cloze
::
::  seer's browser ui is deliberately server-rendered. htmx is the only
::  client-side runtime: links and forms ask the agent for fresh html and
::  replace #seer-app. everything still works as ordinary html without it.
::
|%
+$  page
  $%  [%review reveal=(unit @t)]
      [%inbox ~]
      [%stacks ~]
      [%subscriptions ~]
      [%activity result=(unit operation-receipt)]
      [%settings ~]
      [%stack owner=@p name=@tas]
      [%stack-browse owner=@p name=@tas desk=@t q=@t pick=@t remote=@t]
  ==
::
+$  picker-data
  [%files dek=@tas total=@ud files=(list path)]
::
++  clay-results
  |=  [our=@p ret=tape dek=@tas total=@ud hits=(list path)]
  ^-  manx
  ::  .ret comes from the request's query: only a stack page of this
  ::  app, the page the picker returns to, may become a link target, so
  ::  a crafted javascript: or off-site url never does
  ::
  =?  ret  !=("/apps/seer/stack/" (scag 17 ret))  ""
  =/  shown=(list path)  (scag 200 hits)
  ::  directories implied by the matching files: every proper prefix
  ::  of a hit (mark segment dropped). picking one attaches every
  ::  text file beneath it.
  ::
  =/  dirs=(list path)
    %+  scag  50
    %+  sort
      %~  tap  in
      %+  roll  hits
      |=  [pax=path acc=(set path)]
      =/  stem=path  (snip `path`pax)
      =/  k=@ud  1
      |-  ^-  (set path)
      ?:  (gte k (lent stem))  acc
      $(acc (~(put in acc) (scag k stem)), k +(k))
    aor
  =/  matches  ?:(?=([* ~] hits) "1 match" "{(scow %ud (lent hits))} matches")
  =/  files  ?:(=(total 1) "1 file" "{(scow %ud total)} files")
  =/  meta=tape  "showing {(scow %ud (lent shown))} of {matches} · {files} in {(trip dek)}"
  ;ul.clay-results
    ;li.clay-results-meta
      ; {meta}
    ==
    ;+  ?~  hits  ;span.hidden;
        =/  desk-loc=tape
          "/{(trip (scot %p our))}/{(trip dek)}"
        =/  desk-href=tape
          ?:  =("" ret)  "#"
          "{ret}?pick={desk-loc}"
        ;li
          ;a.clay-file.clay-dir
            =href          desk-href
            =data-locator  desk-loc
            =hx-boost      "false"
            ;+  ;/  "whole desk · {files} as a listing"
          ==
        ==
    ;+  ?^  hits  ;span.hidden;
        ;li.clay-results-meta
          ; no files match
        ==
    ;*  %+  turn  dirs
        |=  dir=path
        ^-  manx
        =/  loc=tape
          "/{(trip (scot %p our))}/{(trip dek)}{(spud dir)}"
        =/  pick-href=tape
          ?:  =("" ret)  "#"
          "{ret}?pick={loc}"
        ;li
          ;a.clay-file.clay-dir
            =href          pick-href
            =data-locator  loc
            =hx-boost      "false"
            ;+  ;/  "{(spud dir)}/"
          ==
        ==
    ;*  %+  turn  shown
        |=  pax=path
        ^-  manx
        =/  loc=tape
          "/{(trip (scot %p our))}/{(trip dek)}{(spud pax)}"
        =/  pick-href=tape
          ?:  =("" ret)  "#"
          "{ret}?pick={loc}"
        ;li
          ;a.clay-file
            =href          pick-href
            =data-locator  loc
            =hx-boost      "false"
            ;+  ;/  (spud pax)
          ==
        ==
  ==
++  render
  |=  $:  our=@p
          stacks=(map @tas stack)
          subscriptions=(map [@p @tas] stack)
          captures=(map @tas capture)
          questions=(map @tas card-question)
          contexts=(map @tas context-source)
          evidence=evidence-state
          models=(map @tas assistant-model)
          changes=(map @tas change-request)
          logins=(map @tas login-request)
          reviews=(list review)
          head-revision=(unit @t)
          =page
          notice=(unit @t)
          picker=(unit picker-data)
          shared=(map path shared-entry)
          remotes=(map @p remote-manifest)
          recents=(list @t)
          stale=(map @tas ?(%stale %gone))
          desks=(list @tas)
          control=agent-state
          learning=learning-state
          accounts=(map ai-provider account-view)
          loader=?
      ==
  ^-  manx
  =/  stack-count=@ud  ~(wyt by stacks)
  =/  subscription-count=@ud  ~(wyt by subscriptions)
  =/  pending-count=@ud
    =/  tree=(map @tas capture)  captures
    |-
    ?~  tree  0
    ;:  add
      ~(wyt by proposals.q.n.tree)
      $(tree l.tree)
      $(tree r.tree)
    ==
  =/  open-change-count=@ud
    =/  tree  changes
    |-
    ?~  tree  0
    =/  open  ?=(?(%pending %working %ready %failed %draft) status.q.n.tree)
    (add ?:(open 1 0) (add $(tree l.tree) $(tree r.tree)))
  =/  inbox-count=@ud  (add pending-count open-change-count)
  =/  library-active=?  ?=(?(%stacks %stack %stack-browse) -.page)
  =/  review-active=?  ?=(%review -.page)
  =/  inbox-active=?  ?=(%inbox -.page)
  =/  shared-active=?  ?=(%subscriptions -.page)
  =/  due-by-stack=(map [@p @tas] @ud)
    ?.  ?|(library-active shared-active)  ~
    %+  roll  reviews
    |=  [rev=review counts=(map [@p @tas] @ud)]
    =/  key  [who.rev stack.rev]
    =/  due  (fall (~(get by counts) key) 0)
    (~(put by counts) key +(due))
  =/  activity-active=?  ?=(%activity -.page)
  =/  settings-active=?  ?=(%settings -.page)
  =/  resolution=(unit tape)
    ?.  inbox-active  ~
    ?:  =(notice `'Card approved and queued for review.')  `"Added to library"
    ?:  =(notice `'Change plan approved.')  `"Changes applied"
    ?:  =(notice `'Proposal rejected.')  `"Rejected"
    ?:  =(notice `'Request closed. No proposed changes were applied.')  `"Rejected"
    ~
  =/  card-panels=?
    ?|  ?=(?(%stack %stack-browse) -.page)
        ?&(review-active ?=(^ reviews) ?=(^ models))
    ==
  =/  work-panels=?
    ?&  inbox-active
        ?=(^ contexts)
        ?|  (~(any by captures) |=(c=capture ?&(?=(%open status.c) ?=(~ proposals.c))))
            (~(any by changes) |=(r=change-request ?=(?(%draft %failed) status.r)))
        ==
    ==
  ::  +reel preserves +tap order within each Inbox scope as +ja prepends.
  ::  Stack panels sort their rows. Frozen packets still use the full map.
  =/  panel-sources=(jar context-scope [@tas context-source])
    ?.  ?|(card-panels work-panels)  ~
    %+  reel  ~(tap by contexts)
    |=  [row=[@tas src=context-source] acc=(jar context-scope [@tas context-source])]
    ?.  active.src.row  acc
    ?.  =(card-panels ?=(%stack -.scope.src.row))  acc
    (~(add ja acc) scope.src.row row)
  =/  available-models=(list [@tas assistant-model])
    ?.  ?|(card-panels inbox-active)  ~
    =/  model-rank
      |=  profile=assistant-model
      ^-  @ud
      ?:  =(%toil provider.profile)  4
      ?:  ?&(=(%codex provider.profile) =(preferred-codex-model:seer model.profile) (~(has by accounts) %codex))
        0
      ?-  role.profile
        %smol     1
        %default  2
        %slow     3
      ==
    %+  sort  ~(tap by models)
    |=  [a=[@tas assistant-model] b=[@tas assistant-model]]
    =/  a-rank=@ud  (model-rank +.a)
    =/  b-rank=@ud  (model-rank +.b)
    ?:  =(a-rank b-rank)
      (lth -.a -.b)
    (lth a-rank b-rank)
  =<  (identify-posts document)
  |%
  ++  identify-posts
    |=  tree=manx
    ^-  manx
    =/  post=?
      ?&  =(%form n.g.tree)
          %+  lien  a.g.tree
          |=  attr=[n=mane v=tape]
          ?&  =(%method n.attr)
              ?|(=("post" v.attr) =("POST" v.attr))
          ==
      ==
    ?.  post
      tree(c (turn c.tree identify-posts))
    =/  operation=tape
      (scow %ux (shax (jam [epoch.control receipt-count.control revision.control tree])))
    =/  identity=(list manx)
      :~
        ;input(type "hidden", name "operation-id", value operation);
        ;input(type "hidden", name "idempotency-epoch", value (scow %da epoch.control));
      ==
    tree(c (weld (turn c.tree identify-posts) identity))
  ::
  ++  json-tree
    |=  value=json
    ^-  manx
    ?~  value  ;span.muted: not available
    ?-  -.value
      %s  ;div.proposal-answer: {(trip p.value)}
      %n  ;span: {(trip p.value)}
      %b  ;span: {?:(p.value "yes" "no")}
      %a
        ;ol
          ;*  %+  turn  p.value
              |=  entry=json
              ;li
                ;+  (json-tree entry)
              ==
        ==
      %o
        ;dl
          ;*  %+  turn  ~(tap by p.value)
              |=  [key=@t entry=json]
              ;div
                ;dt
                  ;strong: {(trip key)}
                ==
                ;dd
                  ;+  (json-tree entry)
                ==
              ==
        ==
    ==
  ::
  ++  projection-complete
    |=  value=json
    ^-  ?
    ?~  value  %.n
    ?.  ?=([%o *] value)  %.n
    =/  complete  (~(get by p.value) 'complete')
    ?~  complete  %.n
    =(u.complete [%b %.y])
  ::
  ++  json-field
    |=  [value=json key=@t]
    ^-  json
    ?.  ?=([%o *] value)  ~
    (fall (~(get by p.value) key) ~)
  ::
  ++  display-time
    |=  when=@da
    ^-  tape
    ?:  =(when *@da)  "Time unavailable"
    =/  date  (yore when)
    =/  months=(list tape)
      ~["Jan" "Feb" "Mar" "Apr" "May" "Jun" "Jul" "Aug" "Sep" "Oct" "Nov" "Dec"]
    =/  month  (snag (dec m.date) months)
    "{(scow %ud d.t.date)} {month} {(trip (decimal-text:seer y.date))}, {(two-digits h.t.date)}:{(two-digits m.t.date)} UTC"
  ::
  ++  iso-time
    |=  when=@da
    ^-  tape
    =/  date  (yore when)
    "{(trip (decimal-text:seer y.date))}-{(two-digits m.date)}-{(two-digits d.t.date)}T{(two-digits h.t.date)}:{(two-digits m.t.date)}:00Z"
  ::
  ++  local-time
    |=  when=@da
    ^-  manx
    ?:  =(when *@da)  ;span: Time unavailable
    ;time(datetime (iso-time when)): {(display-time when)}
  ::
  ++  two-digits
    |=  value=@ud
    ^-  tape
    ?:  (lth value 10)  "0{(scow %ud value)}"
    (scow %ud value)
  ::
  ++  effect-panel
    |=  [preview=plan-preview projection=json headline=(unit @t)]
    ^-  manx
    =/  shared=?
      %+  lien  diffs.preview
      |=  diff=plan-diff
      =/  affected  (lookup-stack our stack.operation.diff)
      ?~  affected  %.n
      ?=(^ subscribers.u.affected)
    ;section.effect-preview
      ;+  ?:  =(%ok status.preview)  ;span.hidden;
          ;p.proposal-conflict: {(trip (problem-description:seer reason.preview))}
      ;+  ?:  (projection-complete projection)  ;span.hidden;
          ;p.proposal-conflict: This change is too large to review here. Ask for a smaller plan before approving it.
      ;+  ?.  (projection-complete projection)  ;span.hidden;
          ;div.diff-list
            ;*  (turn diffs.preview |=(diff=plan-diff (plan-diff-row diff headline)))
          ==
      ;+  ?.  (lien diffs.preview |=(diff=plan-diff ?=(?(%edit-card %rename-stack) kind.operation.diff)))  ;span.hidden;
          ;p.muted: Editing keeps the existing cards' review progress.
      ;+  ?.  (lien diffs.preview |=(diff=plan-diff =(%create-card kind.operation.diff)))  ;span.hidden;
          ;p.muted: New cards enter your review queue.
      ;+  ?.  shared  ;span.hidden;
          ;p.muted: Subscribers to the affected stacks will see these changes.
      ;details.technical
        ;summary: Technical details
        ;+  (json-tree projection)
      ==
    ==
  ::
  ++  plan-diff-row
    |=  [diff=plan-diff headline=(unit @t)]
    ^-  manx
    =/  title=@t
      ?~  after.diff
        ?~(before.diff stack.operation.diff title.u.before.diff)
      title.u.after.diff
    =/  renamed=?
      ?&(?=(^ before.diff) ?=(^ after.diff) !=(title.u.before.diff title.u.after.diff))
    =/  label=tape
      ?-  kind.operation.diff
        %create-stack  "Create stack"
        %rename-stack  "Rename stack"
        %delete-stack  "Delete stack"
        %create-card   "Add card"
        %edit-card     "Update card"
        %delete-card   "Delete card"
        %queue-card    "Add to review queue"
      ==
    =/  heading=tape
      ?:  renamed  label
      "{label} · {(trip title)}"
    ;article.diff-row
      ;+  ?^  headline  ;span.hidden;
          ;h4: {heading}
      ;div.diff-columns
        ;+  ?~  before.diff  ;span.hidden;
            (diff-version "Current" u.before.diff renamed)
        ;+  ?~  after.diff  ;span.hidden;
            (diff-version ?~(before.diff "" "After approval") u.after.diff renamed)
      ==
    ==
  ::
  ++  diff-version
    |=  [label=tape value=[title=@t front=@t back=@t] show-title=?]
    ^-  manx
    ;section.diff-version
      ;+  ?:  =("" label)  ;span.hidden;
          ;p.diff-label: {label}
      ;+  ?.  show-title  ;span.hidden;
          ;strong: {(trip title.value)}
      ;+  ?:  =('' front.value)  ;span.hidden;
          ;div
            ;p.diff-label: Front
            ;p.readable-text: {(trip front.value)}
          ==
      ;+  ?:  =('' back.value)  ;span.hidden;
          ;div
            ;p.diff-label: Back
            ;p.readable-text: {(trip back.value)}
          ==
    ==
  ::
  ++  packet-panel
    |=  [ref=(unit @ux) citations=(list evidence-citation)]
    ^-  manx
    ?~  ref  ;span.hidden;
    =/  packet  (~(get by packets.evidence) u.ref)
    ?~  packet
      ;p.proposal-conflict: The saved sources for this request are unavailable.
    =/  frozen  u.packet
    =/  projection  (packet-projection:ev frozen contexts evidence 262.144)
    =/  blocked  (packet-egress-error:ev frozen contexts evidence)
    =/  quote-error  (validate-citations:ev frozen citations evidence)
    ;details.reveal.request-sources
      =data-persist  "packet|{(scow %ux u.ref)}"
      ;summary: Prepared sources{?~(blocked "" " · Needs attention")}
      ;div.disclosure-body
        ;p
          ;+  ;/("Prepared for {(trip label.profile.request.frozen)} · ")
          ;+  (local-time created-at.frozen)
        ==
        ;+  ?~  blocked
              ;p.muted: Saved for the assistant to use. Check below for anything left out.
            ;p.muted: Not ready to send. Resolve the issue below first.
        ;+  ?~  blocked  ;span.hidden;
            ;p.proposal-conflict: {(trip (problem-description:seer u.blocked))}
        ;+  ?:  (projection-complete projection)  ;span.hidden;
            ;p.muted: Some source material was left out.
        ;+  ?^  entries.frozen  ;span.hidden;
            ;p.muted: No additional sources were selected.
        ;ul.source-summary-list
          ;*  %+  turn  entries.frozen
              |=  entry=packet-entry
              =/  snap
                ?~  snapshot.entry  ~
                (~(get by snapshots.evidence) u.snapshot.entry)
              =/  label=tape
                ?^  snap  (trip label.u.snap)
                =/  source  (~(get by contexts) source.entry)
                ?~(source "Removed source" (trip label.u.source))
              =/  included=?  (included:ev entry)
              =/  state=tape
                ?:  ?&(?=(^ snap) !available.u.snap)  "Saved text deleted"
                ?:  !included
                  ?~  reason.entry  "Not included"
                  ?+  u.reason.entry  "Not included"
                    %excluded       "Not selected"
                    %missing        "Source unavailable"
                    %out-of-scope   "Not linked to this request"
                    %egress-denied  "Permission needed"
                    %archived       "Source removed"
                    %failed         "Could not load source"
                    %not-ready      "Not loaded yet"
                    %stale          "Needs a fresh copy"
                    %purged         "Saved text deleted"
                    %invalid-range  "Excerpt selection is invalid"
                    %budget-omitted  "Request size limit"
                  ==
                ?:  =(`%listing-only reason.entry)  "File names only"
                ?:  ?=(^ reason.entry)  "Excerpt only"
                "Included"
              ;li
                ;span: {label}
                ;span.muted: {state}
              ==
        ==
        ;+  ?~  citations  ;span.hidden;
            ;section
              ;h4: Source quotations
              ;+  ?~  quote-error  ;span.hidden;
                  ;p.proposal-conflict: Some quotations could not be checked against the saved sources.
              ;*  %+  turn  citations
                  |=  citation=evidence-citation
                  ;blockquote.readable-text: {(trip quote.citation)}
              ;p.muted: Check that each quotation supports the answer.
            ==
        ;details.reveal
          ;summary: Full message to the assistant
          ;+  (json-tree (json-field projection 'canonical_prompt'))
        ==
        ;details.technical
          ;summary: Technical details
          ;+  (json-tree projection)
        ==
      ==
    ==
  ::
  ++  learning-panel
    |=  [scope=context-scope objective=@t provider=generation-provider]
    ^-  manx
    =/  projection
      %:  lookup-artifacts:memory
        scope  objective  provider  16  32.768  ['' '' '']  ~
        contexts  evidence  versions.control  learning
      ==
    =/  rows  (json-field projection 'artifacts')
    ?.  ?=([%a *] rows)  ;span.hidden;
    ?~  p.rows  ;span.hidden;
    ;details.reveal
      ;summary: Previous answers and decisions
      ;div.disclosure-body
        ;p.muted: Earlier AI responses for this task. Review their sources before using them again.
        ;*  %+  turn  p.rows
            |=  row=json
            =/  body  (json-field row 'body')
            ;article.history-entry
              ;+  (json-tree (json-field body 'objective'))
              ;+  (json-tree (json-field body 'text'))
              ;+  ?^  body  ;span.hidden;
                  ;p.muted: This earlier response is unavailable for the selected assistant or sources.
            ==
        ;details.technical
          ;summary: Technical details
          ;+  (json-tree projection)
        ==
      ==
    ==
  ::
  ++  scope-learning-panel
    |=  scope=context-scope
    ^-  manx
    =/  ids  (fall (~(get by scope-index.learning) scope) *(set @ux))
    ;div
      ;+  ?~  ids  ;span.hidden;
          ;details.reveal
            ;summary: Past AI responses
            ;+  (learning-panel scope '' %codex)
            ;+  (learning-panel scope '' %claude)
          ==
      ;+  ?.  ?=(%stack -.scope)  ;span.hidden;
          ?~  card.scope  ;span.hidden;
          (observation-panel [%card owner.scope stack.scope u.card.scope])
    ==
  ::
  ++  observation-panel
    |=  key=entity-key
    ^-  manx
    =/  observations
      (fall (~(get by observations.learning) key) *(list learner-observation))
    ?~  observations  ;span.hidden;
    ;details.reveal
      ;summary: Review history
      ;div.disclosure-body
        ;p.muted: Your latest 20 recall ratings for this card.
        ;*  %+  turn  (scag 20 ^-((list learner-observation) observations))
            |=  observation=learner-observation
            ;p.history-entry
              ;+  ;/("{(trip grade.observation)} · ")
              ;+  (local-time at.observation)
            ==
      ==
    ==
  ::
  ++  work-panel
    |=  [key=entity-key return=@t]
    ^-  manx
    =/  record  (~(get by jobs.control) key)
    ?~  record  ;span.hidden;
    =/  work  u.record
    ?:  ?&  =(0 attempt.work)
            =(%cancelled execution.work)
            =(%none effect.work)
        ==
      ;span.hidden;
    ?:  ?&  ?=(~ stop-reason.work)
            !?=(?(%queued %running) execution.work)
            !=(%unknown effect.work)
        ==
      ;span.hidden;
    ;div.work-status(data-key-actions "")
      ;+  ?~  stop-reason.work  ;span.hidden;
          ;p.proposal-conflict: {(trip (problem-description:seer u.stop-reason.work))}
      ;+  ?.  =(%unknown effect.work)  ;span.hidden;
          ;p.proposal-conflict: The assistant may have run, but its result is missing. Check Activity before sending another request; it could be charged twice.
      ;+  ?.  ?|  =(%queued execution.work)
                  =(%running execution.work)
              ==
            ;span.hidden;
          ;form.inline
            =method   "post"
            =action   "/apps/seer/actions/cancel-work"
            =hx-post  "/apps/seer/actions/cancel-work"
            ;input(type "hidden", name "work-kind", value (trip kind.key));
            ;input(type "hidden", name "work-owner", value (scow %p owner.key));
            ;input(type "hidden", name "work-scope", value (trip scope.key));
            ;input(type "hidden", name "work-id", value (trip id.key));
            ;*  ?:  ?=(%stack -.page)
                  (context-return-fields [%stack owner.page name.page ~])
                ?:  ?=(%stack-browse -.page)
                  (context-return-fields [%stack owner.page name.page ~])
                :~
                  ;input(type "hidden", name "return", value (trip return));
                ==
            ;button.danger(type "submit"): Cancel request
          ==
    ==
  ::
  ::  Same stable partition as +sort: exact ties stay behind the pivot.
  ::  Stop before ordering a suffix the page won't display.
  ++  recent-receipts
    |=  [limit=@ud rows=(list operation-receipt)]
    ^-  (list operation-receipt)
    ?~  rows  ~
    ?:  =(0 limit)  ~
    =/  sides
      %+  skid  t.rows
      |=  row=operation-receipt
      ?:  =(at.row at.i.rows)  (gth revision.row revision.i.rows)
      (gth at.row at.i.rows)
    =/  newer  $(rows p.sides)
    =/  left  (sub limit (lent newer))
    ?:  =(0 left)  newer
    (weld newer [i.rows $(rows q.sides, limit (dec left))])
  ::
  ++  activity-page
    ^-  manx
    =/  groups  (skid ~(val by receipts.control) operation-background:seer)
    =/  background  p.groups
    =/  actions  q.groups
    ;section.activity-page
      ;header.page-head
        ;div.page-copy
          ;h1: Activity
        ==
      ==
      ;+  ?.  ?=(%activity -.page)  ;span.hidden;
          ?~  result.page  ;span.hidden;
          ;section.lookup-result
            ;h2: Search result
            ;+  ?.  ?=(?(%receipt-not-found %operation-epoch-expired) reason.u.result.page)
                  (receipt-row u.result.page)
                ;div
                  ;h3: No saved result for {(trip id.u.result.page)}
                  ;p: {(trip (operation-outcome:seer u.result.page))}
                  ;details.technical
                    ;summary: Search details
                    ;p: History date searched: {(scow %da epoch.u.result.page)}
                  ==
                ==
            ;a.quiet-link(href "/apps/seer/activity"): Clear search
          ==
      ;section.activity-section
        ;+  ?^  actions  ;span.hidden;
            ;div.empty-state
              ;h3: No activity yet
              ;a.quiet-link(href "/apps/seer/stacks"): Go to your library
            ==
        ;div.activity-list
          ;*  (turn (recent-receipts 20 actions) receipt-row)
        ==
        ;+  ?.  (gth (lent actions) 20)  ;span.hidden;
            ;p.muted: Showing your latest 20 actions.
      ==
      ;details.reveal.activity-search
        ;summary: Find an action by ID
        ;div.disclosure-body
          ;p.muted: Use an operation ID from your assistant or the technical details of an action.
          ;form
            =data-key-form  ""
            =method  "get"
            =action  "/apps/seer/activity"
            ;label
              ;span: Operation ID
              ;input(name "operation-id", required "", maxlength "128", autocomplete "off", spellcheck "false");
            ==
            ;details.technical
              ;summary: Advanced search
              ;div.disclosure-body
                ;label
                  ;span: History date
                  ;input(name "idempotency-epoch", value (scow %da epoch.control));
                ==
                ;label
                  ;span: Request fingerprint (optional)
                  ;input(name "digest", spellcheck "false");
                ==
              ==
            ==
            ;button.secondary(type "submit"): Find action
          ==
        ==
      ==
      ;+  ?~  background  ;span.hidden;
          ;details.reveal
            ;summary: Background updates · {(scow %ud (lent background))}
            ;div.disclosure-body
              ;p.muted: Routine study activity, model checks, and assistant progress. Showing the latest 20.
              ;div.activity-list
                ;*  (turn (recent-receipts 20 background) receipt-row)
              ==
            ==
          ==
    ==
  ::
  ++  receipt-row
    |=  receipt=operation-receipt
    ^-  manx
    ;details.activity-row(data-key-item "receipt|{(scow %da epoch.receipt)}|{(trip id.receipt)}", tabindex "-1")
      ;summary
        ;span.activity-copy
          ;strong: {(trip (operation-title:seer action.receipt))}
          ;+  ?:  =(%ok status.receipt)  ;span.hidden;
              ;span.activity-description: {(trip (operation-outcome:seer receipt))}
        ==
        ;span.activity-state
          ;+  ?.  =(%ok status.receipt)
                ;span.attention: {(trip (operation-state:seer receipt))}
              ;span.hidden;
          ;+  (local-time at.receipt)
        ==
      ==
      ;div.activity-detail(data-key-actions "")
        ;+  ?.  =(%ok status.receipt)  ;span.hidden;
            ;p: {(trip (operation-outcome:seer receipt))}
        ;+  ?~  work.receipt
              ;div.action-row
                ;*  %+  turn  (scag 3 after.receipt)
                    |=  fence=entity-precondition
                    (related-item key.fence)
              ==
            (related-item u.work.receipt)
        ;details.technical
          ;summary: Technical details
          ;div.disclosure-body
            ;dl.data-grid
              ;div
                ;dt: Operation ID
                ;dd: {(trip id.receipt)}
              ==
              ;div
                ;dt: History date
                ;dd: {(scow %da epoch.receipt)}
              ==
              ;div
                ;dt: Request fingerprint
                ;dd: {(scow %ux digest.receipt)}
              ==
              ;div
                ;dt: Result code
                ;dd: {(trip status.receipt)} / {(trip reason.receipt)}
              ==
              ;div
                ;dt: Library effect
                ;dd: {(trip effect.receipt)}
              ==
              ;div
                ;dt: Initiated by
                ;dd: {(trip authority.receipt)}
              ==
              ;div
                ;dt: State revision
                ;dd: {(scow %ud revision.receipt)}
              ==
              ;div
                ;dt: Approved plan
                ;dd: {?~(plan.receipt "Not applicable" (scow %ux u.plan.receipt))}
              ==
              ;div
                ;dt: Attempt
                ;dd: {?~(attempt.receipt "Not applicable" (scow %ud u.attempt.receipt))}
              ==
            ==
            ;+  ?~  work.receipt  ;span.hidden;
                (work-details u.work.receipt)
            ;details.reveal
              ;summary: Recorded changes
              ;h4: Before
              ;*  (turn before.receipt precondition-row)
              ;h4: After
              ;*  (turn after.receipt precondition-row)
            ==
          ==
        ==
      ==
    ==
  ::
  ++  related-item
    |=  key=entity-key
    ^-  manx
    ?+  kind.key  ;span.hidden;
      %stack
        =/  stack  (lookup-stack owner.key id.key)
        ?~  stack  ;span.hidden;
        ;a.quiet-link(href (stack-url owner.key id.key)): {(stack-title u.stack)}
      %card
        =/  stack  (lookup-stack owner.key scope.key)
        ?~  stack  ;span.hidden;
        =/  item  (~(get by items.u.stack) id.key)
        ?~  item  ;span.hidden;
        ;a.quiet-link(href (stack-url owner.key scope.key)): {(trip title.content.u.item)}
      %capture
        =/  capture  (~(get by captures) id.key)
        ?~  capture  ;span.hidden;
        ;a.quiet-link(href "/apps/seer/inbox"): {(trip title.u.capture)}
      %change
        ;a.quiet-link(href "/apps/seer/inbox"): View change request
      %question
        =/  question  (~(get by questions) id.key)
        ?~  question  ;span.hidden;
        ;a.quiet-link(href (stack-url owner.u.question stack.u.question)): Open related card
      %context
        =/  source  (~(get by contexts) id.key)
        ?~  source  ;span.hidden;
        ?.  ?=(%stack -.scope.u.source)
          ;a.quiet-link(href "/apps/seer/inbox"): View draft sources
        ;a.quiet-link(href (stack-url owner.scope.u.source stack.scope.u.source)): View card sources
      %login
        ;a.quiet-link(href "/apps/seer/settings"): View sign-in
    ==
  ::
  ++  work-details
    |=  key=entity-key
    ^-  manx
    =/  record  (~(get by jobs.control) key)
    ?~  record  ;span.hidden;
    =/  work  u.record
    ;details.reveal
      ;summary: Latest assistant task
      ;div.disclosure-body
        ;p: Attempt {(scow %ud attempt.work)} · {(trip execution.work)} · {(trip checkpoint.work)}
        ;p: Model: {(trip model-id.work)}
        ;p: Calls: {(scow %ud invocations.work)} of {(scow %ud max-invocations.work)}
        ;p: Input: {(scow %ud input-bytes.work)} of {(scow %ud max-input-bytes.work)} bytes
        ;p: Output: {(scow %ud consumed-output-bytes.work)} of {(scow %ud max-output-bytes.work)} bytes
        ;p
          ;+  ;/("Deadline: ")
          ;+  ?~  deadline.work  ;span: Not started
              (local-time u.deadline.work)
        ==
        ;p: Redirects followed: {(scow %ud redirects.work)}
        ;p: Reported usage: {?~(usage.work "Unavailable" (scow %ud u.usage.work))}
        ;p: Reported cost: {?~(cost.work "Unavailable" (scow %ud u.cost.work))}
        ;p: Stop code: {?~(stop-reason.work "None" (trip u.stop-reason.work))}
      ==
    ==
  ::
  ++  precondition-row
    |=  fence=entity-precondition
    ^-  manx
    ;div.provenance
      ;+  (json-tree (key-json:ev key.fence))
      ;p: Content fence · {?:(content.fence "yes" "no")} / review fence · {?:(review.fence "yes" "no")}
      ;+  ?~  seen.fence  ;p: Not observed as present
          (json-tree (version-json:ev u.seen.fence))
    ==
  ::
  ++  work-context-panel
    |=  scope=context-scope
    ^-  manx
    ?>  ?=(?(%capture %change) -.scope)
    =/  rows  (~(get ja panel-sources) scope)
    ;details.context-panel.task-sources
      =data-persist  "work-context|{(trip -.scope)}|{(trip id.scope)}"
      ;summary.context-summary
        ;span.context-title: Sources for this draft · {(scow %ud (lent rows))}
      ==
      ;div.context-body
        ;p.muted: Add the notes, files, or pages the assistant should use. Choose who may read each source before sending a request.
        ;a.quiet-link(href "/apps/seer/inbox"): Refresh sources
        ;*  %+  turn  rows
            |=  [id=@tas source=context-source]
            (context-source-row id source *(set @t))
        ;form.context-form
          =data-context-form  ""
          =method   "post"
          =action   "/apps/seer/actions/add-context-source"
          =hx-post  "/apps/seer/actions/add-context-source"
          ;input(type "hidden", name "scope-kind", value (trip -.scope));
          ;input(type "hidden", name "scope-id", value (trip id.scope));
          ;input(type "hidden", name "return", value "inbox");
          ;label
            ;span: Source type
            ;select(name "kind", data-context-type "")
              ;option(value "note"): Pasted note or local text
              ;option(value "clay"): Ship file
              ;option(value "web"): Public web page
            ==
          ==
          ;label
            ;span: Name (optional)
            ;input(name "label", maxlength "240");
          ==
          ;div.context-fields(data-context-kind "note")
            ;label
              ;span: Source text
              ;textarea(name "content", maxlength "131072");
            ==
          ==
          ;div.context-fields(data-context-kind "clay")
            ;label
              ;span: Ship file path
              ;input(name "locator", maxlength "2048");
            ==
          ==
          ;div.context-fields(data-context-kind "web")
            ;label
              ;span: Public web address
              ;input(name "web-locator", type "url", maxlength "2048");
            ==
            ;p.muted: This ship fetches readable text from the page and stores the snapshot.
          ==
          ;button(type "submit", data-context-submit ""): Attach source
        ==
      ==
    ==
  ::
  ++  capture-packet-form
    |=  [capture-id=@tas prepared=?]
    ^-  manx
    =.  available-models  (skip available-models |=([id=@tas m=assistant-model] =(%toil provider.m)))
    ?~  available-models
      ;p.muted
        ;a(href "/apps/seer/settings"): Connect an assistant
        ;+  ;/(" to prepare sources for this draft.")
      ==
    ;details.reveal
      ;summary: {?:(prepared "Update prepared sources" "Prepare sources for your assistant")}
      ;form
        =method   "post"
        =action   "/apps/seer/actions/prepare-capture"
        =hx-post  "/apps/seer/actions/prepare-capture"
        ;input(type "hidden", name "capture", value (trip capture-id));
        ;label
          ;span: Assistant
          ;select(name "model", required "")
            ;*  %+  turn  available-models
                |=  [id=@tas profile=assistant-model]
                ;option(value (trip id)): {(model-option-label profile)}
          ==
        ==
        ;+  (context-picker (~(get ja panel-sources) [%capture capture-id]))
        ;+  packet-budget-fields
        ;p.muted: Preparing sources does not contact your assistant. To get card suggestions, continue in Codex, Claude Code, or another assistant connected to Seer.
        ;button(type "submit"): {?:(prepared "Update prepared sources" "Prepare sources")}
      ==
    ==
  ::
  ++  packet-budget-fields
    ^-  manx
    ;details.technical
      ;summary: Request size limits
      ;div.context-type-row.disclosure-body
        ;label
          ;span: Total message limit (bytes)
          ;input(type "number", name "max-bytes", min "1024", max "131072", value "32768", required "");
        ==
        ;label
          ;span: Limit per source (bytes)
          ;input(type "number", name "excerpt-bytes", min "1", max "131072", value "8192", required "");
        ==
      ==
    ==
  ::
  ++  context-return-fields
    |=  scope=context-scope
    ^-  (list manx)
    ?:  ?=(%stack -.scope)
      :~
        ;input(type "hidden", name "owner", value (scow %p owner.scope));
        ;input(type "hidden", name "stack", value (trip stack.scope));
      ==
    :~
      ;input(type "hidden", name "scope-kind", value (trip -.scope));
      ;input(type "hidden", name "scope-id", value (trip id.scope));
      ;input(type "hidden", name "return", value "inbox");
    ==
  ::
  ++  context-policy
    |=  source=context-source
    ^-  manx
    ;details.reveal
      ;summary: Saved text and sharing
      ;details.reveal
        ;summary: Read saved text
        ;+  ?~  snapshot.source
              ;p.muted: No saved copy is available yet.
            =/  snap  (~(get by snapshots.evidence) u.snapshot.source)
            ?~  snap  ;p.proposal-conflict: The saved copy is unavailable.
            =/  projection
              (snapshot-projection:ev u.snapshot.source 0 bytes.u.snap 32.768 evidence)
            ;div.disclosure-body
              ;p.muted
                ;+  ;/("Saved ")
                ;+  (local-time retrieved-at.u.snap)
                ;+  ;/(". Showing up to 32 KB.")
              ==
              ;+  (json-tree (json-field projection 'text'))
              ;details.technical
                ;summary: Technical details
                ;+  (json-tree projection)
              ==
            ==
      ==
      ;form
        =method   "post"
        =action   "/apps/seer/actions/set-context-egress"
        =hx-post  "/apps/seer/actions/set-context-egress"
        ;input(type "hidden", name "context-id", value (trip id.source));
        ;*  (context-return-fields scope.source)
        ;fieldset.context-picker
          ;legend: Allow this source to be sent to
          ;*  %+  turn  ^-((list ai-provider) ~[%codex %claude])
              |=  provider=ai-provider
              =/  attrs=mart
                :~  [%type "checkbox"]
                    [%name (trip provider)]
                    [%value "1"]
                ==
              =?  attrs  (~(has in egress.source) provider)
                [[%checked ""] attrs]
              ;label.context-choice
                ;+  [[%input attrs] ~]
                ;span: {?:(=(provider %codex) "Codex" "Claude")}
              ==
        ==
        ;p.muted: Leave both unchecked to keep this source on your ship. Permission changes apply to future requests; previously sent text cannot be recalled.
        ;button.secondary(type "submit"): Save sharing permissions
      ==
      ;form
        =method   "post"
        =action   "/apps/seer/actions/rename-context-source"
        =hx-post  "/apps/seer/actions/rename-context-source"
        ;input(type "hidden", name "context-id", value (trip id.source));
        ;*  (context-return-fields scope.source)
        ;label
          ;span: Source name
          ;input(name "label", value (trip label.source), maxlength "240", required "");
        ==
        ;button.secondary(type "submit"): Rename source
      ==
      ;p.muted
        ;+  ;/("Removing a source keeps the saved copies used by earlier requests. Manage those copies in ")
        ;a(href "/apps/seer/settings"): Settings.
      ==
    ==
  ::
  ++  scope-exists
    |=  scope=context-scope
    ^-  ?
    ?-  -.scope
      %capture  (~(has by captures) id.scope)
      %change   (~(has by changes) id.scope)
      %stack
        =/  stack  (lookup-stack owner.scope stack.scope)
        ?~  stack  %.n
        ?~  card.scope  %.y
        (~(has by items.u.stack) u.card.scope)
    ==
  ::
  ++  settings-page
    ^-  manx
    ;section.settings-page
      ;header.page-head
        ;div.page-copy
          ;h1: Settings
        ==
      ==
      ;+  (login-panel 'settings')
      ;+  maintenance-panel
      ;h2: History
      ;details.reveal
        ;summary: Clear activity history
        ;div.disclosure-body
          ;p.muted: Finish running requests first. Clearing history invalidates old forms. Reload other tabs afterward.
          ;form
            =data-key-form  ""
            =method   "post"
            =action   "/apps/seer/actions/retire-operation-epoch"
            =hx-post  "/apps/seer/actions/retire-operation-epoch"
            ;label.context-choice
              ;input(type "checkbox", required "");
              ;span: I have checked my outstanding requests and want to clear this history.
            ==
            ;button.danger(type "submit"): Clear activity history
          ==
        ==
      ==
    ==
  ::
  ++  maintenance-panel
    ^-  manx
    =/  orphans
      %+  skim  ~(tap by contexts)
      |=  [id=@tas source=context-source]
      ?&(active.source !(scope-exists scope.source))
    =/  snapshots
      %+  sort
        %+  skim  ~(val by snapshots.evidence)
        |=  snapshot=evidence-snapshot
        available.snapshot
      |=  [a=evidence-snapshot b=evidence-snapshot]
      (gth retrieved-at.a retrieved-at.b)
    ;section.settings-section
      ;h2: Storage
      ;details.reveal
        ;summary: Remove unused sources
        ;div.disclosure-body
          ;p: {(scow %ud (lent orphans))} {?:(=((lent orphans) 1) "source belongs" "sources belong")} to cards, stacks, or drafts that have been removed.
          ;*  %+  turn  (scag 20 ^-((list [@tas context-source]) orphans))
              |=  [id=@tas source=context-source]
              ;p: {(trip label.source)}
          ;+  ?~  orphans  ;span.hidden;
          ;form.inline
            =data-key-form  ""
            =method   "post"
            =action   "/apps/seer/actions/archive-orphan-contexts"
            =hx-post  "/apps/seer/actions/archive-orphan-contexts"
            ;button.secondary(type "submit"): Archive unused sources
          ==
          ;p.muted: Remove unreferenced copies older than 30 days. Archiving alone keeps the text.
          ;form.inline
            =data-key-form  ""
            =method   "post"
            =action   "/apps/seer/actions/collect-retained"
            =hx-post  "/apps/seer/actions/collect-retained"
            ;button.secondary(type "submit"): Remove unused copies
          ==
        ==
      ==
      ;details.reveal
        ;summary: Permanently delete saved source text
        ;div.disclosure-body
          ;p.muted: Deleting a copy also removes retained AI text that depends on it. Copies supporting approved cards are protected.
          ;+  ?^  snapshots  ;span.hidden;
              ;p: There are no saved copies to delete.
          ;+  ?~  snapshots  ;span.hidden;
              ;form
                =data-key-form  ""
                =method   "post"
                =action   "/apps/seer/actions/purge-evidence"
                =hx-post  "/apps/seer/actions/purge-evidence"
                ;label
                  ;span: Saved source copy
                  ;select(name "snapshot-ref", required "")
                    ;option(value ""): Choose a saved copy
                    ;*  %+  turn  (scag 100 ^-((list evidence-snapshot) snapshots))
                        |=  snapshot=evidence-snapshot
                        ;option(value (scow %ux id.snapshot), data-at (iso-time retrieved-at.snapshot), data-label (trip label.snapshot)): {(trip label.snapshot)} · {(display-time retrieved-at.snapshot)}
                  ==
                ==
                ;p.muted: Showing the latest 100 saved copies.
                ;label.context-choice
                  ;input(type "checkbox", required "");
                  ;span: Permanently delete this saved text and the AI text that depends on it.
                ==
                ;button.danger(type "submit"): Delete saved text
              ==
          ;details.technical
            ;summary: Delete a copy that is not listed
            ;p.muted: Enter the full saved-copy reference, beginning with 0x.
            ;form
              =data-key-form  ""
              =method   "post"
              =action   "/apps/seer/actions/purge-evidence"
              =hx-post  "/apps/seer/actions/purge-evidence"
              ;label
                ;span: Saved-copy reference
                ;input(name "snapshot-ref", required "", maxlength "128", autocomplete "off", spellcheck "false");
              ==
              ;label.context-choice
                ;input(type "checkbox", required "");
                ;span: Permanently delete this saved text and the AI text that depends on it.
              ==
              ;button.danger(type "submit"): Delete saved text
            ==
          ==
        ==
      ==
    ==
  ::
  ++  document
    ^-  manx
    =/  viewport=tape
      "width=device-width, initial-scale=1, viewport-fit=cover"
    =/  light-scheme=tape  "(prefers-color-scheme: light)"
    =/  dark-scheme=tape   "(prefers-color-scheme: dark)"
    =/  status-attrs=mart
      :~  [%id "request-status"]
          [%class "request-status"]
          [%role "status"]
          [%aria-label "Loading"]
      ==
    ::  a tab keeps the shell it loaded and swaps in only #seer-app. a
    ::  shell older than the conditional answer route leaves that route's
    ::  409 an error, so the refused card would stay on screen: reload into
    ::  the current shell. the current shell clears the error first, so
    ::  this does nothing there
    ::
    =/  stale-shell-reload=tape
      ;:  weld
        "if (event.detail.isError) "
        "if (event.detail.xhr.status === 409) "
        "if (event.detail.pathInfo.requestPath"
        " === '/apps/seer/actions/conditional-answer') "
        "location.reload()"
      ==
    :-  [%html ~[[%lang "en"]]]
    :~
      ;head
        ;meta(charset "utf-8");
        ;meta(name "viewport", content viewport);
        ;meta(name "theme-color", content "#efeae0", media light-scheme);
        ;meta(name "theme-color", content "#14120f", media dark-scheme);
        ;link(rel "icon", type "image/png", href "/apps/seer/tile.png");
        ;title: Seer
        ;script(src "/apps/seer/htmx-min.js");
        ;script:'''
                (function () {
                  "use strict";
                  document.documentElement.classList.add("kb");
                  var done = 0;
                  var progress = 0;
                  var open = {};
                  var prefix = "";
                  var prefixTimer = null;
                  var lastTargetKey = "";
                  var mq =
                    window.matchMedia("(prefers-reduced-motion: reduce)");
                  var TARGETS = [
                    ".item-summary",
                    ".stack-link",
                    "details > summary",
                    "[data-review-card]",
                    "[data-key-item]",
                    "[data-key-form]",
                    ".card-form",
                    ".ai-form",
                    ".command-form"
                  ].join(",");
                  var lastItemIndex = 0;
                  var hintTimer = null;
                  function move() { return mq.matches ? "auto" : "smooth"; }
                  function q(s) { return document.querySelector(s); }
                  function qa(s, scope = document) {
                    return Array.from(scope.querySelectorAll(s));
                  }
                  function root() { return q("[data-review]"); }
                  function flip() { return q("[data-review] details.flip"); }
                  // The ship holds a cloze card's answer back until its link
                  // is followed, so its bar is a link and not a summary.
                  function clozeBar(shown) {
                    return q("[data-review] .cloze" + (shown ? "[data-shown]"
                      : ":not([data-shown])") + " > .flip-bar");
                  }
                  function typing(t) {
                    var tag = t && t.tagName ? t.tagName : "";
                    return tag === "INPUT" || tag === "TEXTAREA"
                      || tag === "SELECT" || (t && t.isContentEditable);
                  }
                  function actionable(t) {
                    return t && t.closest
                      ? t.closest("button, a, summary")
                      : null;
                  }
                  function inClosedDetails(el) {
                    var node = el;
                    while (node && node !== document.body) {
                      var parent = node.parentElement;
                      if (parent && parent.tagName === "DETAILS" && !parent.open
                        && node.tagName !== "SUMMARY") {
                        return true;
                      }
                      node = parent;
                    }
                    return false;
                  }
                  function visible(el) {
                    if (!el || el.hidden || el.closest("[hidden]")
                      || inClosedDetails(el)) {
                      return false;
                    }
                    var r = el.getBoundingClientRect();
                    return r.width > 0 && r.height > 0;
                  }
                  function targets() {
                    return qa(TARGETS).filter(visible);
                  }
                  function activeTarget() {
                    var ae = document.activeElement;
                    if (ae && ae.closest) {
                      var found = ae.closest(TARGETS);
                      if (found) { return found; }
                    }
                    return q("[data-vim-active]");
                  }
                  // The review card keeps its own keys (space, 1-4, esc);
                  // it is never part of the item ring or item actions.
                  // Marked forms (Settings maintenance, Activity lookup) ride the
                  // same ring as items so j/k can reach them on those pages.
                  function items() {
                    return qa(
                      "[data-key-item]:not([data-review-card]), [data-key-form]"
                    ).filter(visible);
                  }
                  function ringOwner(el) {
                    if (!el) { return null; }
                    if (el.matches("[data-key-form]")) { return el; }
                    return itemOf(el);
                  }
                  function itemOf(el) {
                    return el && el.closest
                      ? el.closest("[data-key-item]")
                      : null;
                  }
                  function keyItem(el) {
                    var item = itemOf(el);
                    return item && !item.matches("[data-review-card]")
                      ? item
                      : null;
                  }
                  // A stack card is one ring stop: its summary speaks for
                  // every control inside the card.
                  function cardOf(el) {
                    var card = el && el.closest(".item");
                    return card && card.querySelector(".item-summary");
                  }
                  function selectedItem() {
                    var t = activeTarget();
                    return t && t.matches("[data-key-item]")
                      && !t.matches("[data-review-card]") ? t : null;
                  }
                  function nearestIndex(list) {
                    var anchor = window.innerHeight * .34;
                    return list.reduce(function (best, el, i) {
                      return Math.abs(
                        el.getBoundingClientRect().top - anchor
                      ) < Math.abs(
                        list[best].getBoundingClientRect().top - anchor
                      ) ? i : best;
                    }, 0);
                  }
                  function appendChord(text) {
                    var hud = document.createElement("div");
                    hud.className = "vim-chord";
                    hud.setAttribute("data-key-chord", "");
                    hud.setAttribute("role", "status");
                    hud.textContent = text;
                    document.body.appendChild(hud);
                  }
                  function hint(text) {
                    var old = q("[data-key-chord]");
                    if (old) { old.remove(); }
                    appendChord(text);
                    clearTimeout(hintTimer);
                    hintTimer = setTimeout(function () {
                      var shown = q("[data-key-chord]");
                      if (shown && shown.textContent === text) { shown.remove(); }
                    }, 1_600);
                  }
                  function targetKey(el) {
                    if (!el) { return ""; }
                    var item = itemOf(el);
                    if (item) {
                      return "item:" + item.getAttribute("data-key-item");
                    }
                    var persistent = el.closest("[data-persist]");
                    if (persistent) {
                      return "persist:"
                        + persistent.getAttribute("data-persist");
                    }
                    var link = el.closest("a[href]");
                    return link ? "href:" + link.getAttribute("href") : "";
                  }
                  function findTarget(key) {
                    if (!key) { return null; }
                    var all = targets();
                    for (var i = 0; i < all.length; i++) {
                      if (targetKey(all[i]) === key) { return all[i]; }
                    }
                    return null;
                  }
                  function clearTarget() {
                    qa("[data-vim-active]").forEach(function (old) {
                      old.removeAttribute("data-vim-active");
                    });
                    qa("[data-vim-selected]").forEach(function (old) {
                      old.removeAttribute("data-vim-selected");
                    });
                  }
                  function focusTarget(el, quiet) {
                    if (!el) { return; }
                    clearTarget();
                    el.setAttribute("data-vim-active", "");
                    var card = el.closest(".item");
                    if (card) { card.setAttribute("data-vim-selected", ""); }
                    if (!el.hasAttribute("tabindex")
                      && !el.matches(
                        "a, button, input, textarea, select, summary")) {
                      el.tabIndex = -1;
                    }
                    el.focus({ preventScroll: true });
                    if (!quiet) {
                      el.scrollIntoView({ block: "nearest", behavior: move() });
                    }
                    lastTargetKey = targetKey(el);
                    if (el.matches("[data-key-item], [data-key-form]")) {
                      lastItemIndex = Math.max(0, items().indexOf(el));
                    }
                  }
                  function itemHint(item) {
                    if (item.querySelector("[data-key-actions]")) {
                      return "Enter decisions · Tab next control · o details";
                    }
                    if (item.matches("a[href]")) { return "Enter open"; }
                    return "o toggle";
                  }
                  function scrollPage(pixels) {
                    window.scrollBy({ top: pixels, behavior: move() });
                  }
                  function scrollToBottom() {
                    window.scrollTo({
                      top: document.body.scrollHeight,
                      behavior: move()
                    });
                  }
                  function moveTarget(step) {
                    var cards = qa(".item-list .item-summary").filter(visible);
                    if (cards.length) {
                      var cardIndex = cards.indexOf(cardOf(activeTarget()));
                      cardIndex = cardIndex < 0
                        ? (step > 0 ? 0 : cards.length - 1)
                        : (cardIndex + step + cards.length) % cards.length;
                      focusTarget(cards[cardIndex]);
                      return;
                    }
                    var rows = items();
                    if (rows.length) {
                      var rowIndex = rows.indexOf(ringOwner(activeTarget()));
                      rowIndex = rowIndex < 0
                        ? nearestIndex(rows)
                        : (rowIndex + step + rows.length) % rows.length;
                      focusTarget(rows[rowIndex]);
                      hint(itemHint(rows[rowIndex]));
                      return;
                    }
                    var all = targets();
                    if (!all.length) {
                      scrollPage(step * 140);
                      return;
                    }
                    var current = activeTarget();
                    var index = all.indexOf(current);
                    if (index < 0) {
                      index = nearestIndex(all);
                    } else {
                      index =
                        Math.max(0, Math.min(all.length - 1, index + step));
                    }
                    focusTarget(all[index]);
                  }
                  function focusedDetails() {
                    var target = activeTarget();
                    if (!target) { return null; }
                    if (target.matches("summary")) {
                      return target.parentElement;
                    }
                    if (target.matches("[data-key-item]:not([data-review-card])")) {
                      if (target.matches("details")) { return target; }
                      var folds = qa("details", target).filter(visible);
                      var preview = folds.find(function (d) {
                        return !d.matches(".technical");
                      });
                      return preview || folds[0] || null;
                    }
                    return target.closest("details");
                  }
                  function setFold(mode) {
                    var d = focusedDetails();
                    if (!d) { return false; }
                    var next = mode === "toggle" ? !d.open : mode === "open";
                    if (d.open === next) { return false; }
                    d.open = next;
                    var summary = d.querySelector(":scope > summary");
                    if (summary) { focusTarget(summary); }
                    return true;
                  }
                  function setAllFolds(opened) {
                    // Nested folds count too: their parents open in the same pass.
                    qa("main details").filter(function (d) {
                      return !d.hidden && !d.closest("[hidden]");
                    }).forEach(function (d) {
                      d.open = opened;
                    });
                  }
                  function focusForm() {
                    var target = activeTarget();
                    if (!target) { return false; }
                    var form = target.matches("form")
                      ? target
                      : target.closest("form");
                    if (!form) { return false; }
                    var field = form.querySelector(
                      "textarea, input:not([type=hidden]), select, button"
                    );
                    if (field) { field.focus(); return true; }
                    return false;
                  }
                  function firstControl(scope, selector) {
                    function usable(c) { return visible(c) && !c.disabled; }
                    if (scope.matches(selector) && usable(scope)) { return scope; }
                    return qa(selector, scope).find(usable);
                  }
                  function focusActions(item) {
                    var boxes = item.querySelectorAll("[data-key-actions]");
                    for (var i = 0; i < boxes.length; i++) {
                      var control = firstControl(
                        boxes[i],
                        "textarea, input:not([type=hidden]), select, button, a[href]"
                      );
                      if (control) { control.focus(); return true; }
                    }
                    return false;
                  }
                  function focusItemField(item) {
                    var field = firstControl(
                      item, "textarea, input:not([type=hidden])"
                    );
                    if (field) { field.focus(); return true; }
                    return false;
                  }
                  function openAssistant() {
                    var assistant = q("[data-review] details.assistant");
                    if (assistant) { assistant.open = true; }
                    var target = activeTarget();
                    var scope = assistant || (target && target.closest(".item"))
                      || q(".item[open]");
                    if (scope && scope.matches && scope.matches(".item")) {
                      scope.open = true;
                      var panel = scope.querySelector(".card-assistant");
                      if (panel) { panel.open = true; }
                    }
                    var field = scope && scope.querySelector
                      ? scope.querySelector(".ai-form textarea")
                      : null;
                    if (field) { field.focus(); return true; }
                    if (assistant) {
                      var summary = assistant.querySelector(":scope > summary");
                      if (summary) { focusTarget(summary); }
                      return true;
                    }
                    return false;
                  }
                  function grade(n) {
                    var f = flip();
                    if (!(f && f.open) && !clozeBar(true)) { return; }
                    var b = document.querySelectorAll(
                      "[data-review] .grade-row button"
                    );
                    if (b[n] && !b[n].disabled) { b[n].click(); }
                  }
                  function help(opened) {
                    var d = q("[data-key-help]");
                    if (!d) { return; }
                    if (opened === false) { d.close(); }
                    else if (!d.open) { d.showModal(); }
                  }
                  function go(path) {
                    var links = qa("a[href]");
                    var link = links.find(function (a) {
                      return a.getAttribute("href") === path;
                    });
                    if (link) { link.click(); }
                    else { window.location.href = path; }
                  }
                  function chordText(kind) {
                    return kind === "g"
                      ? "g · r Review · i Inbox · l Library · s Shared · "
                        + "g Top · b Bottom · a Assistant · ? Help"
                      : "z · a Toggle · o Open · c Close · "
                        + "R Open all · M Close all";
                  }
                  function clearPrefix() {
                    prefix = "";
                    clearTimeout(prefixTimer);
                    prefixTimer = null;
                    var hud = q("[data-key-chord]");
                    if (hud) { hud.remove(); }
                  }
                  function startPrefix(next) {
                    clearPrefix();
                    prefix = next;
                    appendChord(chordText(next));
                    prefixTimer = setTimeout(clearPrefix, 1_600);
                  }
                  function runPrefix(kind, key) {
                    if (kind === "g") {
                      if (key === "r") { go("/apps/seer/review"); return; }
                      if (key === "i") { go("/apps/seer/inbox"); return; }
                      if (key === "l") { go("/apps/seer/stacks"); return; }
                      if (key === "s") {
                        go("/apps/seer/subscriptions");
                        return;
                      }
                      if (key === "g") {
                        window.scrollTo({ top: 0, behavior: move() });
                        return;
                      }
                      if (key === "b") { scrollToBottom(); return; }
                      if (key === "a") { openAssistant(); return; }
                      if (key === "?") { help(true); }
                      return;
                    }
                    if (key === "a") { setFold("toggle"); return; }
                    if (key === "o") { setFold("open"); return; }
                    if (key === "c") { setFold("close"); return; }
                    if (key === "R") { setAllFolds(true); return; }
                    if (key === "M") { setAllFolds(false); }
                  }
                  function fuzzyScore(n, h) {
                    n = n.toLowerCase(); h = h.toLowerCase();
                    var s = 0, prev = -2, hi = 0;
                    for (var i = 0; i < n.length; i++) {
                      var idx = h.indexOf(n[i], hi);
                      if (idx < 0) { return -1; }
                      s += 1;
                      if (idx === prev + 1) { s += 2; }
                      if (idx === 0 || h[idx - 1] === "/") { s += 3; }
                      prev = idx; hi = idx + 1;
                    }
                    return s;
                  }
                  function fuzzFilter(input) {
                    var box = input.closest(".clay-picker");
                    if (!box) { return; }
                    var list = box.querySelector(".clay-results");
                    if (!list) { return; }
                    var q = input.value.trim();
                    var rows = qa("li", list).filter(function (li) {
                      return !li.classList.contains("clay-results-meta");
                    });
                    // Keep the server order and summary on this result set,
                    // including when HTMX caches the filtered markup.
                    var scored = rows.map(function (li, index) {
                      if (!li.dataset.order) { li.dataset.order = index; }
                      if (!q) { return [0, Number(li.dataset.order), li]; }
                      var a = li.querySelector("a.clay-file");
                      var loc = a ? (a.getAttribute("data-locator") || "") : "";
                      return [fuzzyScore(q, loc), loc.length, li];
                    });
                    scored.sort(function (x, y) {
                      return (y[0] - x[0]) || (x[1] - y[1]);
                    });
                    var shown = 0;
                    scored.forEach(function (p) {
                      var vis = !q || (p[0] >= 0 && shown < 100);
                      p[2].hidden = !vis;
                      if (vis) { shown += 1; list.appendChild(p[2]); }
                    });
                    var meta = list.querySelector(".clay-results-meta");
                    if (meta) {
                      if (!meta.dataset.summary) {
                        meta.dataset.summary = meta.textContent;
                      }
                      meta.textContent = q
                        ? shown + " of " + rows.length + " loaded files match"
                        : meta.dataset.summary;
                    }
                  }
                  function contextFormStatus(form, message, state) {
                    var status =
                      form.querySelector("[data-context-file-status]");
                    if (!status) { return; }
                    status.textContent = message || "";
                    if (state) { status.setAttribute("data-state", state); }
                    else { status.removeAttribute("data-state"); }
                  }
                  function syncContextForm(form) {
                    var select = form.querySelector("[data-context-type]");
                    if (!select) { return; }
                    var file = select.querySelector('option[value="file"]');
                    if (file) { file.disabled = false; }
                    var kind = select.value || "note";
                    form.querySelectorAll(
                      "[data-context-kind]"
                    ).forEach(function (section) {
                      var active =
                        section.getAttribute("data-context-kind") === kind;
                      section.hidden = !active;
                      section.querySelectorAll(
                        "input, textarea, select"
                      ).forEach(function (field) {
                        field.disabled = !active;
                      });
                    });
                    var button = form.querySelector("[data-context-submit]");
                    if (button) {
                      var labels = {
                        note: "Add note",
                        clay: "Attach ship file",
                        file: "Attach local file",
                        web: "Fetch web page"
                      };
                      button.textContent = labels[kind] || "Add source";
                      var content =
                        form.querySelector("[data-context-file-content]");
                      button.disabled =
                        kind === "file" && !(content && content.value);
                    }
                    var pickerHost = form.closest("details.context-add");
                    if (pickerHost) {
                      var pickerBlock =
                        pickerHost.querySelector("[data-clay-picker]");
                      if (pickerBlock) { pickerBlock.hidden = kind !== "clay"; }
                    }
                  }
                  function syncContextForms() {
                    qa("[data-context-form]").forEach(syncContextForm);
                  }
                  async function loadContextFile(input) {
                    var form = input.closest("[data-context-form]");
                    var file = input.files && input.files[0];
                    if (!form) { return; }
                    var content =
                      form.querySelector("[data-context-file-content]");
                    var locator =
                      form.querySelector("[data-context-file-locator]");
                    var label = form.querySelector("input[name=label]");
                    if (content) { content.value = ""; }
                    if (locator) { locator.value = ""; }
                    syncContextForm(form);
                    if (!file) {
                      contextFormStatus(form, "");
                      return;
                    }
                    if (file.size > 131072) {
                      contextFormStatus(
                        form,
                        "Choose a text file smaller than 128 KB.",
                        "error"
                      );
                      return;
                    }
                    contextFormStatus(
                      form, "Reading " + file.name + "…", "working"
                    );
                    try {
                      var text = await file.text();
                      if (input.files[0] !== file) { return; }
                      if (new TextEncoder().encode(text).length > 131072) {
                        throw new Error(
                          "Choose a text file smaller than 128 KB."
                        );
                      }
                      if (text.indexOf("\u0000") >= 0) {
                        throw new Error("That file is not plain text.");
                      }
                      if (!text.trim()) {
                        throw new Error("That file is empty.");
                      }
                      if (content) { content.value = text; }
                      if (locator) { locator.value = file.name; }
                      if (label && !label.value.trim()) {
                        label.value = file.name;
                      }
                      contextFormStatus(
                        form,
                        file.name + " · "
                          + Math.max(1, Math.ceil(file.size / 1024))
                          + " KB ready",
                        "ready"
                      );
                      syncContextForm(form);
                    } catch (error) {
                      if (input.files[0] !== file) { return; }
                      if (content) { content.value = ""; }
                      contextFormStatus(
                        form,
                        error.message || "That file could not be read.",
                        "error"
                      );
                      syncContextForm(form);
                    }
                  }
                  // A revealed back stays open only while each render
                  // shows the same card at the same revision. Forget any
                  // other reveal, so a revision that comes back is closed.
                  function forgetReveals() {
                    var rendered = {};
                    qa("details[data-persist]").forEach(function (d) {
                      rendered[d.getAttribute("data-persist")] = true;
                    });
                    Object.keys(open).forEach(function (key) {
                      if (key.indexOf("reveal|") === 0 && !rendered[key]) {
                        delete open[key];
                      }
                    });
                  }
                  function sync() {
                    syncContextForms();
                    var r = root();
                    if (r) {
                      var left =
                        parseInt(r.getAttribute("data-remaining") || "0", 10);
                      var total = done + left;
                      var bar = q("[data-progress]");
                      var fill = q("[data-progress-fill]");
                      if (bar && fill && total > 0) {
                        r.toggleAttribute("data-finished", !left && progress < 1);
                        fill.style.setProperty("--from", progress);
                        progress = done / total;
                        fill.style.transform = "scaleX(" + progress + ")";
                        bar.hidden = false;
                      }
                      var fresh = q("[data-fresh]");
                      var full = q("[data-complete]");
                      if (fresh && full && left === 0 && done > 0) {
                        fresh.hidden = true;
                        full.hidden = false;
                        var line = q("[data-complete-line]");
                        if (line) {
                          var noun = done === 1 ? " card" : " cards";
                          line.textContent = String(done) + noun + " reviewed.";
                        }
                      }
                    } else {
                      done = 0;
                      progress = 0;
                    }
                    forgetReveals();
                    qa("details[data-persist]").forEach(function (d) {
                      var key = d.getAttribute("data-persist");
                      if (open[key] !== undefined) { d.open = open[key]; }
                    });
                  }
                  document.addEventListener("toggle", function (e) {
                    var t = e.target;
                    if (t && t.matches && t.matches("details[data-persist]")) {
                      open[t.getAttribute("data-persist")] = t.open;
                    }
                  }, true);
                  // htmx puts a page back from its history cache with no
                  // swap event, and with the markup it was left with, an
                  // open back included. A back is open there only if the
                  // page before had the same card at the same revision open.
                  document.addEventListener("htmx:historyRestore", function () {
                    // Cached markup keeps disabled fields and file status,
                    // not the live selection or the file itself.
                    qa("[data-context-form]").forEach(function (form) {
                      var input = form.querySelector("[data-context-file]");
                      if (input) { loadContextFile(input); }
                      else { syncContextForm(form); }
                    });
                    forgetReveals();
                    var flips = qa('details[data-persist^="reveal|"]');
                    flips.forEach(function (d) {
                      d.open = open[d.getAttribute("data-persist")] === true;
                    });
                  });
                  document.addEventListener("click", function (e) {
                    var summary = e.target && e.target.closest
                      ? e.target.closest(".item-summary")
                      : null;
                    if (summary) { focusTarget(summary); }
                    var pick = e.target && e.target.closest
                      ? e.target.closest("a.clay-file")
                      : null;
                    if (pick) {
                      var pickScope =
                        pick.closest("details.context-add") || document;
                      var pickForm =
                        pickScope.querySelector("[data-context-form]");
                      if (pickForm) {
                        e.preventDefault();
                        var locator = pickForm.querySelector(
                          '[data-context-kind="clay"] input[name="locator"]'
                        );
                        if (locator) {
                          locator.value =
                            pick.getAttribute("data-locator") || "";
                        }
                        var kindSelect =
                          pickForm.querySelector("[data-context-type]");
                        if (kindSelect) { kindSelect.value = "clay"; }
                        syncContextForm(pickForm);
                      }
                    }
                  });
                  document.addEventListener("input", function (e) {
                    if (e.target && e.target.matches
                      && e.target.matches('.clay-search input[name="q"]')) {
                      fuzzFilter(e.target);
                    }
                  });
                  function maybeAutoLoad(scope) {
                    if (!scope) { return; }
                    var picker = scope.querySelector("[data-clay-picker]");
                    if (!picker || picker.hidden) { return; }
                    var form = picker.querySelector("form.clay-search");
                    var desk =
                      form && form.querySelector('select[name="desk"]');
                    var box = picker.querySelector("#clay-results-box")
                      || picker.querySelector("[id^=clay-results]");
                    if (!form || !desk || !desk.value) { return; }
                    if (box && box.querySelector("ul.clay-results, a.clay-file")) { return; }
                    if (form.clayRequest) { return; }
                    form.requestSubmit();
                  }
                  document.addEventListener("toggle", function (e) {
                    if (e.target && e.target.matches
                      && e.target.matches("details.context-add")
                      && e.target.open) {
                      maybeAutoLoad(e.target);
                    }
                  }, true);
                  document.addEventListener("htmx:afterSwap", function (e) {
                    if (e.target && e.target.id === "clay-results-box") {
                      var picker = e.target.closest(".clay-picker");
                      var q = picker
                        && picker.querySelector('.clay-search input[name="q"]');
                      if (q && q.value.trim()) { fuzzFilter(q); }
                    }
                  });
                  document.addEventListener("change", function (e) {
                    if (e.target && e.target.matches
                      && e.target.matches("[data-context-type]")) {
                      var host = e.target.closest("[data-context-form]");
                      syncContextForm(host);
                      if (e.target.value === "clay") {
                        maybeAutoLoad(e.target.closest("details.context-add"));
                      }
                    }
                    if (e.target && e.target.matches
                      && e.target.matches("[data-context-file]")) {
                      loadContextFile(e.target);
                    }
                  });
                  document.addEventListener("htmx:beforeRequest", function (e) {
                    var el = e.detail ? e.detail.elt : null;
                    lastTargetKey = targetKey(activeTarget()) || lastTargetKey;
                    if (el && el.hasAttribute
                      && el.hasAttribute("data-grade")) {
                      done += 1;
                    }
                  });
                  document.addEventListener("htmx:responseError", function (e) {
                    var el = e.detail ? e.detail.elt : null;
                    if (el && el.hasAttribute
                      && el.hasAttribute("data-grade") && done > 0) {
                      done -= 1;
                    }
                  });
                  // A refused conditional answer is a 409 that still
                  // renders the review page: show it, and uncount it.
                  document.addEventListener("htmx:beforeSwap", function (e) {
                    var d = e.detail;
                    if (d && d.xhr && d.xhr.status === 409 && d.pathInfo
                      && d.pathInfo.requestPath
                        === "/apps/seer/actions/conditional-answer") {
                      d.shouldSwap = true;
                      d.isError = false;
                      if (done > 0) { done -= 1; }
                    }
                  });
                  document.addEventListener("htmx:afterSwap", function (e) {
                    sync();
                    const key = e.detail.requestConfig.pollKey;
                    if (key !== undefined) { return focusTarget(findTarget(key), true); }
                    requestAnimationFrame(() => {
                      if (typing(document.activeElement)) { return; }
                      const restored = findTarget(lastTargetKey);
                      if (restored) { return focusTarget(restored, true); }
                      if (lastTargetKey.startsWith("item:")) {
                        var rows = items();
                        if (rows.length) {
                          return focusTarget(rows[Math.min(lastItemIndex, rows.length - 1)], true);
                        }
                      }
                      var card = q("[data-review-card]");
                      if (card && (!document.activeElement || document.activeElement === document.body)) {
                        focusTarget(card);
                      }
                    });
                  });
                  document.addEventListener("click", function (e) {
                    var opener = e.target && e.target.closest
                      ? e.target.closest("[data-key-help-open]")
                      : null;
                    if (opener) { e.preventDefault(); help(true); }
                  });
                  document.addEventListener("keydown", function (e) {
                    if (e.ctrlKey || e.metaKey || e.altKey) { return; }
                    var t = e.target;
                    if (typing(t)) {
                      if (e.key === "Escape") {
                        var back = cardOf(t) || t.closest("form");
                        var owner = keyItem(t);
                        t.blur();
                        if (owner) {
                          focusTarget(owner, true);
                        } else if (back && back.matches(TARGETS)) {
                          focusTarget(back);
                        }
                      }
                      return;
                    }
                    var dlg = q("[data-key-help]");
                    if (dlg && dlg.open) {
                      if (e.key === "?") { e.preventDefault(); help(false); }
                      return;
                    }
                    var key = e.key;
                    if (prefix) {
                      e.preventDefault();
                      var activePrefix = prefix;
                      clearPrefix();
                      runPrefix(activePrefix, key);
                      return;
                    }
                    if (e.repeat
                      && !["j", "k", "J", "K", "d", "u", "G"].includes(key)) {
                      if (key === " ") { e.preventDefault(); }
                      return;
                    }
                    if (key === "g" || key === "z") {
                      e.preventDefault();
                      startPrefix(key);
                      return;
                    }
                    if (key === "?") { e.preventDefault(); help(true); return; }
                    if (key === "j" || key === "k") {
                      e.preventDefault();
                      moveTarget(key === "j" ? 1 : -1);
                      return;
                    }
                    if (key === "J" || key === "K") {
                      e.preventDefault();
                      scrollPage(key === "J" ? 140 : -140);
                      return;
                    }
                    if (key === "d" || key === "u") {
                      e.preventDefault();
                      var half = window.innerHeight / 2;
                      scrollPage(key === "d" ? half : -half);
                      return;
                    }
                    if (key === "G") {
                      e.preventDefault();
                      scrollToBottom();
                      return;
                    }
                    if (key === "o") {
                      if (setFold("toggle")) { e.preventDefault(); }
                      return;
                    }
                    if (key === "l") {
                      if (setFold("open")) { e.preventDefault(); return; }
                      var reveal = flip();
                      if (reveal && !reveal.open) {
                        e.preventDefault();
                        reveal.open = true;
                      }
                      var show = clozeBar(false);
                      if (show) { e.preventDefault(); show.click(); }
                      return;
                    }
                    if (key === "h" || key === "Escape") {
                      var ae = document.activeElement;
                      var host = key === "Escape" && (keyItem(ae) || cardOf(ae));
                      if (host && ae !== host) {
                        e.preventDefault();
                        focusTarget(host, host.matches("[data-key-item]"));
                        return;
                      }
                      if (setFold("close")) { e.preventDefault(); return; }
                      var shown = flip();
                      var hide = clozeBar(true);
                      if (hide) {
                        e.preventDefault();
                        hide.click();
                      } else if (shown && shown.open) {
                        e.preventDefault();
                        shown.open = false;
                        if (shown.contains(ae)) {
                          focusTarget(shown.querySelector("summary"));
                        }
                      } else if (key === "Escape") {
                        var selected = q("[data-vim-active]");
                        if (selected) { clearTarget(); selected.blur(); }
                      }
                      return;
                    }
                    if (key === "Enter") {
                      if (actionable(t)) { return; }
                      var row = selectedItem();
                      var focused = document.activeElement;
                      var inside = row && focused && focused !== row
                        && row.contains(focused);
                      if (row && !inside) {
                        if (focusActions(row)) { e.preventDefault(); return; }
                        if (row.matches("a[href]")) { return; }
                        if (setFold("toggle")) { e.preventDefault(); }
                        return;
                      }
                      if (activeTarget() && activeTarget().matches("form")) {
                        e.preventDefault();
                        focusForm();
                      }
                      return;
                    }
                    if (key === "i") {
                      var picked = selectedItem();
                      if (picked && focusItemField(picked)) {
                        e.preventDefault();
                        return;
                      }
                      if (focusForm()) { e.preventDefault(); return; }
                      if (openAssistant()) { e.preventDefault(); }
                      return;
                    }
                    if (key === " ") {
                      var f = flip();
                      var masked = clozeBar(false);
                      // Space opens a focused summary but not a link.
                      if (e.target.matches(".cloze > .flip-bar")) {
                        e.preventDefault();
                        e.target.click();
                        return;
                      }
                      if (!(f || masked || clozeBar(true))
                        || actionable(e.target)) { return; }
                      e.preventDefault();
                      if (masked) { masked.click(); }
                      else if (!f || f.open) { grade(2); }
                      else { f.open = true; }
                      return;
                    }
                    if (key === "1" || key === "2"
                      || key === "3" || key === "4") {
                      if (root()) {
                        e.preventDefault();
                        grade(parseInt(key, 10) - 1);
                      }
                    }
                  });
                  if (document.readyState === "loading") {
                    document.addEventListener("DOMContentLoaded", sync);
                  } else {
                    sync();
                  }
                })();
                '''
        ;script:'''
                // Only a send survives validation and both cancelable hooks.
                // Keep the live request out of HTMX's cached markup.
                document.addEventListener("htmx:beforeSend", function (e) {
                  var form = e.detail.requestConfig.elt;
                  if (!form.matches("form.clay-search")) { return; }
                  var xhr = e.detail.xhr;
                  form.clayRequest = xhr;
                  xhr.addEventListener("loadend", function () {
                    if (form.clayRequest === xhr) { delete form.clayRequest; }
                  });
                });
                '''
        ;script:'''
                document.addEventListener("htmx:afterRequest", function (e) {
                  var d = e.detail;
                  // Transport errors have status zero and no failed flag.
                  // A lost reply does not mean the action was rejected.
                  if (d.requestConfig.verb !== "post"
                    || (!d.failed && d.xhr.status !== 0)) { return; }
                  var notice = document.getElementById("request-notice");
                  if (!notice) { return; }
                  notice.className = "flash";
                  notice.setAttribute("role", "alert");
                  notice.textContent =
                    "Action not confirmed. Check Activity before trying again.";
                  notice.scrollIntoView({ block: "center" });
                });
                '''
        ;script:'''
                document.addEventListener("input", function (event) {
                  const field = event.target;
                  if (field.closest(".poll-region")) {
                    field.toggleAttribute("data-unsaved", field.value !== field.defaultValue);
                  }
                });
                document.addEventListener("htmx:beforeSwap", function (e) {
                  const d = e.detail;
                  if (!d.requestConfig.elt.matches('[hx-trigger^="every "]')) { return; }
                  const active = document.activeElement;
                  const inside = d.target.contains(active);
                  const editable = inside && active.closest("input, textarea, select, [contenteditable]");
                  if (editable || document.querySelector("[data-key-help][open]")
                    || d.target.querySelector("[data-unsaved]")) {
                    e.preventDefault();
                    return;
                  }
                  // Snapshot only focus this swap will remove, not the last
                  // keyboard selection elsewhere on the page.
                  if (d.target.id !== "session") {
                    const row = inside && active.closest("[data-key-item]");
                    d.requestConfig.pollKey = row ? "item:" + row.dataset.keyItem : "";
                  }
                });
                '''
        ;script:'''
                // A question may commit an edit. Its history is a separate
                // swap target so the composer can keep an unsent follow-up.
                document.addEventListener("htmx:beforeSwap", function (event) {
                  const d = event.detail;
                  if (event.defaultPrevented || !d.shouldSwap
                    || !d.target.id.startsWith("questions-")) { return; }
                  const page = document.createElement("template");
                  page.innerHTML = d.serverResponse;
                  const session = d.target.closest("[data-review]");
                  if (session) {
                    const card = session.querySelector("[data-review-card]");
                    const next = page.content.querySelector("[data-review-card]");
                    if (!next || card.dataset.keyItem !== next.dataset.keyItem
                      || !page.content.getElementById(d.target.id)) {
                      // The assistant and its actions belong to the old card,
                      // or to a cloze card that changed and is masked again.
                      d.target.setAttribute("hx-select-oob", "#review-count");
                      d.target = session;
                      d.selectOverride = "#session";
                    } else if (card.querySelector(".flip").dataset.persist !==
                               next.querySelector(".flip").dataset.persist) {
                      card.replaceWith(next);
                      htmx.process(next);
                    }
                    return;
                  }
                  const item = d.target.closest(".item");
                  const updated = page.content.getElementById(d.target.id)?.closest(".item");
                  if (!updated) { return; }
                  for (const selector of [".item-copy", ".card-content"]) {
                    const current = item.querySelector(selector);
                    const replacement = updated.querySelector(selector);
                    if (!current.isEqualNode(replacement)) { current.replaceWith(replacement); }
                  }
                });
                '''
        ;script:'''
                // The grades occupy the reveal button's exact rectangle.
                // Keyboard activation and grade shortcuts have detail zero.
                document.addEventListener("click", function (event) {
                  if (event.detail === 0) return;
                  const flip = event.target.closest("details.flip");
                  if (!flip) return;
                  if (!flip.open && event.target.closest(".flip-bar")) {
                    flip.pointerGradeAfter = event.timeStamp + 300;
                  } else if (event.timeStamp < flip.pointerGradeAfter
                             && event.target.closest(".grade-row button")) {
                    event.preventDefault();
                  }
                }, true);
                // A cloze card's grades arrive with a swap: wait from there.
                let revealing = false;
                let clozeGradeAfter = 0;
                document.addEventListener("htmx:afterSwap", function () {
                  if (revealing && document.querySelector(".cloze[data-shown]")) {
                    clozeGradeAfter = performance.now() + 300;
                  }
                  revealing = false;
                });
                document.addEventListener("click", function (event) {
                  if (event.detail === 0) return;
                  if (event.target.closest(".cloze:not([data-shown]) > .flip-bar")) {
                    revealing = true;
                  } else if (event.timeStamp < clozeGradeAfter
                             && event.target.closest(".cloze .grade-row button")) {
                    event.preventDefault();
                  }
                }, true);
                '''
        ;script:'''
                document.addEventListener("keydown", function () {
                  document.documentElement.dataset.kbd = "";
                }, true);
                document.addEventListener("pointerdown", function () {
                  delete document.documentElement.dataset.kbd;
                }, true);
                '''
        ;script:'''
                (function () {
                  function slug(text, prefix) {
                    const key = text.trim().normalize("NFKD").toLowerCase()
                      .replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
                    if (!key) return text.trim() ? prefix : "";
                    const id = /^[0-9]/.test(key) ? prefix + "-" + key : key;
                    return id.slice(0, 48).replace(/-$/, "");
                  }
                  document.addEventListener("input", function (event) {
                    const field = event.target;
                    const form = field.closest("form[data-slug]");
                    if (!form) return;
                    const title = form.elements.namedItem("title");
                    const id = form.elements.namedItem("name");
                    if (field === title || field === id) {
                      field.toggleAttribute("data-manual", !!field.value);
                    }
                    if (field.name === "front" && !title.hasAttribute("data-manual")) {
                      title.value = field.value.trim().split(String.fromCharCode(10), 1)[0].slice(0, 80);
                    }
                    if (field !== id && !id.hasAttribute("data-manual")) {
                      id.value = slug(title.value, form.dataset.slug);
                    }
                    form.querySelector("[data-address]").textContent = id.value;
                  });
                  document.addEventListener("invalid", function (event) {
                    const fold = event.target.closest("details.address");
                    if (fold) fold.open = true;
                  }, true);
                })();
                '''
        ;script:'''
                (function () {
                  const wide = matchMedia("(min-width: 1100px)");
                  function inspect() {
                    const list = document.querySelector(".stack-layout .item-list");
                    if (!list || !wide.matches || list.querySelector(":scope > details[open]")) return;
                    const first = list.querySelector(".item") || list.querySelector(".card-composer");
                    if (first) first.open = true;
                  }
                  document.addEventListener("DOMContentLoaded", inspect);
                  wide.addEventListener("change", inspect);
                  document.addEventListener("htmx:afterSettle", function (event) {
                    const form = event.detail.requestConfig.elt;
                    const add = document.querySelector(".card-composer");
                    if (add && form.matches("form.card-form")) {
                      const notice = document.getElementById("request-notice");
                      // A duplicate ID also returns a successful HTTP response.
                      if (notice.querySelector("p")?.textContent !== "Card added.") {
                        const fresh = add.querySelector(".card-form");
                        // Keep the new operation envelope, not the refused one.
                        for (const name of ["front", "back", "title", "name"]) {
                          const field = fresh.elements.namedItem(name);
                          const previous = form.elements.namedItem(name);
                          field.value = previous.value;
                          field.toggleAttribute("data-manual", previous.hasAttribute("data-manual"));
                        }
                        fresh.querySelector("[data-address]").value = fresh.elements.namedItem("name").value;
                        fresh.querySelector(".address").open = true;
                        notice.tabIndex = -1;
                        notice.setAttribute("role", "alert");
                        fresh.before(notice);
                      }
                      add.open = true;
                    } else if (event.target.id === "seer-app") {
                      inspect();
                    }
                  });
                  document.addEventListener("focusin", function (event) {
                    if (wide.matches && document.documentElement.hasAttribute("data-kbd") &&
                        event.target.matches('.item[name="inspector"] > .item-summary')) {
                      event.target.parentElement.open = true;
                    }
                  });
                  document.addEventListener("toggle", function (event) {
                    if (event.target.open && event.target.matches(".card-composer")) {
                      const notice = event.target.querySelector("#request-notice");
                      if (notice) {
                        notice.focus({ preventScroll: true });
                        notice.scrollIntoView({ block: "center" });
                        return;
                      }
                      event.target.querySelector('[name="front"]').focus();
                      if (!wide.matches) event.target.scrollIntoView({ block: "start" });
                    }
                  }, true);
                  document.addEventListener("keydown", function (event) {
                    if (event.key !== "Enter" || !(event.metaKey || event.ctrlKey) || event.isComposing) return;
                    const form = event.target.closest(".card-form");
                    if (!form) return;
                    event.preventDefault();
                    if (!event.repeat) form.requestSubmit();
                  });
                  document.addEventListener("click", function (event) {
                    if (!event.target.matches(".assist-edit")) return;
                    const panel = event.target.closest(".item").querySelector(".card-assistant");
                    panel.open = true;
                    panel.querySelector('[name="mode"]').value = "edit";
                    panel.querySelector('[name="question"]').focus();
                  });
                })();
                '''
        ;script:'''
                (function () {
                  const date = new Intl.DateTimeFormat(undefined, { dateStyle: "medium" });
                  const time = new Intl.DateTimeFormat(undefined, { timeStyle: "short" });
                  const full = new Intl.DateTimeFormat(undefined, { dateStyle: "medium", timeStyle: "short" });
                  function localize(root) {
                    root.querySelectorAll("time[datetime]").forEach(function (stamp) {
                      const instant = new Date(stamp.dateTime);
                      const list = stamp.closest(".activity-list");
                      if (list) {
                        const day = date.format(instant);
                        const row = stamp.closest(".activity-row");
                        if (list.dataset.day !== day) {
                          const heading = document.createElement("h3");
                          heading.className = "activity-day";
                          heading.textContent = day;
                          row.before(heading);
                          list.dataset.day = day;
                        }
                      }
                      stamp.textContent = (list ? time : full).format(instant);
                    });
                    root.querySelectorAll("option[data-at]").forEach(function (option) {
                      option.textContent = option.dataset.label + " · " + full.format(new Date(option.dataset.at));
                    });
                  }
                  document.addEventListener("DOMContentLoaded", function () { localize(document); });
                  document.addEventListener("htmx:afterSwap", function (event) {
                    localize(event.target);
                    const result = event.target.querySelector(".resolved");
                    if (!result) return;
                    const decision = event.detail.xhr.decision;
                    if (!decision) return;
                    if (decision.title) result.prepend(decision.title + " · ");
                    const queue = result.parentElement;
                    const rows = queue.querySelectorAll("[data-key-item]");
                    const next = rows[decision.index];
                    if (next) next.before(result);
                    else queue.append(result);
                  });
                  document.addEventListener("htmx:beforeSwap", function (event) {
                    const form = event.detail.requestConfig.elt;
                    const queue = form.closest(".inbox-queue");
                    if (!queue) return;
                    const row = form.closest("[data-key-item]");
                    if (!row) return;
                    event.detail.xhr.decision = {
                      index: Array.from(queue.querySelectorAll("[data-key-item]")).indexOf(row),
                      title: row.querySelector("h3")?.textContent
                    };
                  });
                })();
                '''
        ;style:'''
               :root {
                 color-scheme: light dark;
                 --bg: #efeae0;
                 --surface: #fffdf8;
                 --card: var(--surface);
                 --surface-2: #e6e0d3;
                 --ink: #211e19;
                 --muted: #5d574c;
                 --soft: var(--muted);
                 --line: #d6cfbf;
                 --edge: #8a8272;
                 --line-strong: var(--edge);
                 --accent: #2b41b8;
                 --on-accent: #fffdf8;
                 --accent-wash: #e8eafa;
                 --focus: var(--accent);
                 --cursor: var(--accent);
                 --cursor-tint: var(--accent-wash);
                 --danger: #a5291c;
                 --ok: #1f6b35;
                 --warn: #7a4d00;
                 --chrome: rgba(239,234,224,.92);
                 --shadow-card: 0 0 0 1px rgba(60,48,24,.08),
                   0 1px 2px rgba(60,48,24,.08), 0 12px 32px -8px rgba(60,48,24,.16);
                 --shadow: var(--shadow-card);
                 --r-control: 6px;
                 --r-panel: 10px;
                 --r-card: 14px;
                 --r-pill: 999px;
                 --font-card: "Newsreader", ui-serif, "New York", Charter, Georgia, serif;
                 --font-ui: ui-sans-serif, system-ui, -apple-system, "Segoe UI", sans-serif;
                 --font-mono: ui-monospace, SFMono-Regular, Menlo, monospace;
                 --ease-out: cubic-bezier(.23,1,.32,1);
                 --ease-drawer: cubic-bezier(.32,.72,0,1);
               }
               @media (prefers-color-scheme: dark) {
                 :root {
                   --bg: #14120f;
                   --surface: #201d18;
                   --surface-2: #2a261f;
                   --ink: #efe9dc;
                   --muted: #b0a897;
                   --line: #3a352c;
                   --edge: #7d7566;
                   --accent: #9aabff;
                   --on-accent: #10142b;
                   --accent-wash: #23263a;
                   --danger: #ff9285;
                   --ok: #86c795;
                   --warn: #dcae58;
                   --chrome: rgba(20,18,15,.92);
                   --shadow-card: 0 0 0 1px rgba(255,244,220,.09),
                     0 16px 40px -12px rgba(0,0,0,.55);
                 }
               }
               @media (prefers-contrast: more) { :root { --line: var(--edge); } }
               * { box-sizing: border-box; }
               ::selection { background: var(--ink); color: var(--bg); }
               [hidden] { display: none !important; }
               html {
                 background: var(--bg);
                 color: var(--ink);
                 font-family: var(--font-ui);
                 font-variant-numeric: tabular-nums;
                 accent-color: var(--accent);
                 font-size: 16px;
               }
               body {
                 margin: 0;
                 min-height: 100vh;
                 -webkit-font-smoothing: antialiased;
               }
               a { color: inherit; }
               button, input, textarea, select { font: inherit; }
               button, .button {
                 align-items: center;
                 background: var(--accent);
                 border: 1px solid transparent;
                 border-radius: var(--r-control);
                 color: var(--on-accent);
                 cursor: pointer;
                 display: inline-flex;
                 font-size: .875rem;
                 font-weight: 650;
                 justify-content: center;
                 min-height: 2.6rem;
                 padding: .62rem .9rem;
                 text-decoration: none;
               }
               button:focus-visible,
               .button:focus-visible,
               input:focus-visible,
               textarea:focus-visible,
               select:focus-visible,
               summary:focus-visible,
               a:focus-visible {
                 outline: 2px solid var(--focus);
                 outline-offset: 2px;
               }
               button.secondary, .button.secondary {
                 background: var(--surface);
                 border-color: var(--line);
                 color: var(--ink);
               }
               button.danger {
                 background: transparent;
                 border-color: var(--line);
                 color: var(--danger);
               }
               input, textarea, select {
                 background: var(--surface);
                 border: 1px solid var(--edge);
                 border-radius: var(--r-control);
                 caret-color: var(--focus);
                 color: var(--ink);
                 max-width: 100%;
                 min-width: 0;
                 padding: .72rem .78rem;
                 width: 100%;
               }
               textarea {
                 field-sizing: content;
                 line-height: 1.5;
                 max-height: min(32rem, 60vh);
                 min-height: 7.5rem;
                 resize: vertical;
               }
               label {
                 color: var(--muted);
                 display: grid;
                 font-size: .875rem;
                 font-weight: 550;
                 gap: .4rem;
                 min-width: 0;
               }
               form { display: grid; gap: .85rem; min-width: 0; }
               h1, h2, h3, h4, p { margin: 0; }
               h1 {
                 font-size: 1.75rem;
                 font-weight: 650;
                 letter-spacing: -.035em;
                 line-height: 1.08;
               }
               h2 {
                 font-size: 1.05rem;
                 font-weight: 650;
                 letter-spacing: -.015em;
               }
               h3 { font-size: .95rem; font-weight: 650; }
               .app-shell {
                 display: grid;
                 grid-template-columns: 15.5rem minmax(0, 1fr);
                 min-height: 100vh;
               }
               .sidebar {
                 background: var(--surface-2);
                 border-right: 1px solid var(--line);
                 display: flex;
                 flex-direction: column;
                 min-height: 100vh;
                 padding: 1.2rem .75rem;
                 position: sticky;
                 top: 0;
               }
               .brand {
                 display: block;
                 font-size: 1.05rem;
                 font-weight: 700;
                 padding: .65rem .75rem 1.4rem;
                 text-decoration: none;
               }
               .primary-nav {
                 border-top: 1px solid var(--line);
                 display: grid;
               }
               .nav-link {
                 align-items: center;
                 border-bottom: 1px solid var(--line);
                 color: var(--muted);
                 display: flex;
                 gap: .75rem;
                 justify-content: space-between;
                 padding: .8rem .75rem;
                 text-decoration: none;
               }
               .nav-link.active {
                 box-shadow: inset 2px 0 0 var(--ink);
                 color: var(--ink);
               }
               .nav-label {
                 align-items: center;
                 display: inline-flex;
                 gap: .45rem;
                 min-width: 0;
               }
               .nav-key {
                 background: transparent;
                 border: 1px solid var(--line);
                 border-radius: var(--r-control);
                 color: var(--soft);
                 display: none;
                 font-size: .75rem;
                 font-weight: 500;
                 letter-spacing: .025em;
                 line-height: 1;
                 padding: .18rem .28rem;
                 white-space: nowrap;
               }
               .nav-link.active .nav-key {
                 border-color: var(--line-strong);
                 color: var(--muted);
               }
               .nav-count {
                 color: var(--soft);
                 font-size: .75rem;
               }
               .sidebar-foot {
                 color: var(--muted);
                 font-family: var(--font-mono);
                 font-size: .75rem;
                 margin-top: auto;
                 padding: 1rem .75rem 0;
               }
               .workspace { min-width: 0; position: relative; }
               .request-status {
                 background: var(--ink);
                 height: 3px;
                 left: 0;
                 opacity: 0;
                 position: absolute;
                 right: 0;
                 top: 0;
                 transition: opacity .15s ease .12s;
                 z-index: 2;
               }
               .request-status.htmx-request { opacity: 1; }
               .content {
                 margin: 0 auto;
                 max-width: 980px;
                 padding: 3.4rem 3.5rem 7rem;
               }
               .page-head {
                 align-items: end;
                 border-bottom: 1px solid var(--line);
                 display: flex;
                 gap: 2rem;
                 justify-content: space-between;
                 margin-bottom: 1.5rem;
                 padding-bottom: 1.35rem;
               }
               .page-copy { display: grid; gap: .45rem; }
               .muted { color: var(--muted); line-height: 1.5; }
               .meta {
                 color: var(--muted);
                 font-size: .75rem;
               }
               .section { margin-top: 1.5rem; }
               .panel {
                 background: var(--surface);
                 border: 1px solid var(--line);
                 border-radius: var(--r-panel);
                 padding: 1.15rem;
               }
               .two {
                 display: grid;
                 gap: .8rem;
                 grid-template-columns:
                   repeat(auto-fit, minmax(min(100%, 14rem), 1fr));
               }
               .stack-list {
                 background: var(--surface);
                 border: 1px solid var(--line);
                 border-radius: var(--r-panel);
                 overflow: hidden;
               }
               .stack-row + .stack-row { border-top: 1px solid var(--line); }
               .stack-link {
                 align-items: center;
                 display: flex;
                 gap: 1rem;
                 justify-content: space-between;
                 min-height: 4.6rem;
                 padding: 1rem 1.1rem;
                 text-decoration: none;
               }
               .stack-name { display: grid; gap: .28rem; min-width: 0; }
               .row-end {
                 align-items: end;
                 color: var(--muted);
                 display: grid;
                 flex: none;
                 font-size: .75rem;
                 gap: .25rem;
                 text-align: right;
               }
               .flash {
                 background: var(--surface-2);
                 border: 1px solid var(--line);
                 border-radius: var(--r-panel);
                 display: grid;
                 gap: .5rem;
                 line-height: 1.55;
                 margin-bottom: 1rem;
                 padding: .8rem 1rem;
               }
               .empty {
                 color: var(--muted);
                 display: grid;
                 gap: .55rem;
                 padding-block: 1rem;
               }
               .pill {
                 border: 1px solid var(--line);
                 border-radius: var(--r-pill);
                 color: var(--muted);
                 font-size: .8rem;
                 padding: .25rem .5rem;
                 white-space: nowrap;
               }
               .prompt { white-space: pre-wrap; }
               details.reveal {
                 border-top: 1px solid var(--line);
                 min-width: 0;
                 overflow-wrap: anywhere;
               }
               details.reveal > summary {
                 cursor: pointer;
                 font-size: .9375rem;
                 font-weight: 650;
                 list-style-position: inside;
                 padding: 1rem 1.2rem;
               }
               .answer { white-space: pre-wrap; }
               .key-hint {
                 border: 1px solid var(--line);
                 border-radius: var(--r-control);
                 color: var(--muted);
                 display: none;
                 font-size: .75rem;
                 line-height: 1;
                 padding: .18rem .32rem;
               }
               /* Keyboard hints show only where the keys work: the script is
                  running and the primary pointer is a mouse or trackpad. A
                  phone or tablet never sees them, whatever its width. */
               @media (hover: hover) and (pointer: fine) {
                 html.kb .key-hint, html.kb .nav-key { display: inline-block; }
                 html.kb .key-hint-button { display: flex; }
                 /* The bottom tab bar and the fixed utility nav have no room. */
                 @media (max-width: 650px) {
                   html.kb .nav-key, html.kb .key-hint-button,
                   html.kb .key-hint { display: none; }
                 }
               }
               dialog.key-help {
                 background: var(--surface);
                 border: 1px solid var(--line);
                 border-radius: var(--r-panel);
                 color: var(--ink);
                 padding: 1.5rem;
                 width: min(22rem, calc(100vw - 2rem));
               }
               dialog.key-help::backdrop {
                 backdrop-filter: blur(2px);
                 background: rgba(17, 17, 16, .35);
               }
               .key-title { font-size: 1rem; }
               .key-list { display: grid; gap: .6rem; margin: 1.1rem 0 1.3rem; }
               .key-row {
                 align-items: baseline;
                 display: flex;
                 flex-direction: row-reverse;
                 gap: 1rem;
                 justify-content: space-between;
               }
               .key-row dt { display: flex; flex: none; gap: .3rem; }
               .key-row dd {
                 color: var(--muted);
                 font-size: .875rem;
                 line-height: 1.4;
                 margin: 0;
               }
               kbd.key {
                 background: var(--surface-2);
                 border: 1px solid var(--line);
                 border-bottom-width: 2px;
                 border-radius: var(--r-control);
                 color: var(--ink);
                 font-size: .75rem;
                 font-weight: 600;
                 line-height: 1;
                 padding: .28rem .42rem;
               }
               .key-close button { width: 100%; }
               .review-done { padding: 4rem 1rem 2rem; text-align: center; }
               .done-block { display: grid; gap: .8rem; justify-items: center; }
               .done-title {
                 font-family: var(--font-card);
                 font-size: 1.5rem;
                 font-weight: 400;
                 letter-spacing: -.01em;
               }
               .done-copy {
                 color: var(--muted);
                 line-height: 1.55;
                 max-width: 26rem;
               }
               .done-block .button { margin-top: .6rem; }
               '''
        ;style:'''
               .stack-head {
                 align-items: start;
                 display: flex;
                 gap: 1rem;
                 justify-content: space-between;
               }
               .breadcrumb {
                 color: var(--muted);
                 display: inline-block;
                 font-size: .75rem;
                 margin-bottom: 1rem;
                 padding-block: .5rem;
                 text-decoration: none;
               }
               .action-row { display: flex; flex-wrap: wrap; gap: .55rem; }
               .ai-card {
                 border-top: 1px solid var(--line);
                 container-type: inline-size;
                 display: grid;
                 gap: .85rem;
                 margin-top: 1rem;
                 min-width: 0;
                 padding-top: 1rem;
               }
               .ai-head {
                 align-items: center;
                 display: flex;
                 gap: 1rem;
                 justify-content: space-between;
               }
               .ai-history { display: grid; gap: .75rem; }
               .ai-turn {
                 background: var(--surface-2);
                 border-radius: var(--r-panel);
                 display: grid;
                 gap: .55rem;
                 padding: .85rem;
               }
               .ai-question { font-weight: 650; line-height: 1.45; }
               .ai-answer {
                 border-top: 1px solid var(--line);
                 line-height: 1.55;
                 padding-top: .55rem;
                 white-space: pre-wrap;
               }
               .ai-revision {
                 border-top: 1px solid var(--line);
                 padding-top: .55rem;
               }
               .ai-revision > summary {
                 color: var(--muted);
                 cursor: pointer;
                 font-size: .78rem;
                 font-weight: 650;
               }
               .ai-diff {
                 display: grid;
                 gap: .65rem;
                 grid-template-columns: repeat(2, minmax(0, 1fr));
                 padding-top: .75rem;
               }
               .ai-version {
                 display: grid;
                 gap: .4rem;
               }
               .ai-version p {
                 font-size: .875rem;
                 line-height: 1.5;
                 margin: 0;
                 white-space: pre-wrap;
               }
               .ai-waiting {
                 align-items: center;
                 color: var(--muted);
                 display: flex;
                 font-size: .875rem;
                 gap: .65rem;
                 line-height: 1.45;
                 min-height: 4rem;
               }
               .thinking-dots {
                 align-items: center;
                 display: inline-flex;
                 flex: none;
                 gap: 3px;
                 height: .8rem;
               }
               .thinking-dots span {
                 animation: seer-thinking-dot 1.55s ease-in-out infinite;
                 background: currentColor;
                 border-radius: 50%;
                 height: 4px;
                 opacity: .22;
                 width: 4px;
               }
               .thinking-dots span:nth-child(2) { animation-delay: .16s; }
               .thinking-dots span:nth-child(3) { animation-delay: .32s; }
               @keyframes seer-thinking-dot {
                 0%, 70%, 100% { opacity: .2; transform: translateY(0); }
                 35% { opacity: .85; transform: translateY(-1px); }
               }
               .ai-form {
                 background: transparent;
                 display: grid;
                 gap: .7rem;
                 min-width: 0;
               }
               .ai-form-row {
                 align-items: end;
                 display: grid;
                 gap: .65rem;
                 grid-template-columns: minmax(8rem, .6fr) minmax(12rem, 1fr) minmax(10rem, .8fr);
                 min-width: 0;
               }
               .ai-form-row > * { min-width: 0; }
               .ai-form textarea {
                 max-height: min(24rem, 55vh);
                 min-height: 3rem;
               }
               .inline { display: inline; }
               .inline button { width: auto; }
               .capture {
                 background: var(--surface);
                 border: 1px solid var(--line);
                 overflow: clip;
               }
               .capture-head {
                 align-items: start;
                 border-bottom: 1px solid var(--line);
                 display: flex;
                 justify-content: space-between;
                 padding: 1.15rem;
               }
               .capture-head > .inline { flex: none; }
               .capture-copy { display: grid; gap: .35rem; min-width: 0; overflow-wrap: anywhere; }
               .capture-meta {
                 align-items: center;
                 color: var(--muted);
                 display: flex;
                 flex-wrap: wrap;
                 gap: .4rem .7rem;
               }
               .proposal { padding: 1.15rem; }
               .proposal + .proposal { border-top: 1px solid var(--line); }
               .proposal-head {
                 align-items: start;
                 display: flex;
                 gap: 1rem;
                 justify-content: space-between;
               }
               .proposal-body { display: grid; gap: .9rem; margin-top: 1rem; }
               .proposal-answer {
                 background: var(--surface-2);
                 padding: .85rem 1rem;
               }
               .provenance {
                 border-top: 1px solid var(--line);
                 color: var(--muted);
                 display: grid;
                 font-size: .875rem;
                 gap: .4rem;
                 padding-top: .8rem;
               }
               .decision-row {
                 align-items: center;
                 display: flex;
                 flex-wrap: wrap;
                 gap: .55rem;
                 justify-content: flex-end;
               }
               .decision-row form { display: block; }
               .proposal-conflict { color: var(--danger); }
               .command-form {
                 border-top: 1px solid var(--line);
                 padding-top: 1rem;
               }
               .change-body { padding: 1rem 1.15rem 1.15rem; }
               .hidden { display: none; }
               /* Keyboard cursor: one 1px hairline in a muted ink-blue on a
                  cooler sheet. It rings whatever stands alone (a card, a form,
                  a summary) and rules the margin of whatever sits in a list.
                  No shadow, no lift: the pointer's hover stays warm, the
                  cursor stays cool. */
               [data-vim-active], [data-vim-active]:focus-visible {
                 outline: 1px solid var(--cursor);
                 outline-offset: 3px;
               }
               .item-summary[data-vim-active] { outline: none; }
               form[data-vim-active] { border-radius: var(--r-control); }
               .flip > .flip-bar[data-vim-active] { outline-offset: -4px; }
               .capture[data-vim-active] {
                 border-color: var(--cursor);
                 outline: none;
               }
               .capture[data-vim-active] { background: var(--cursor-tint); }
               .stack-row[data-vim-active],
               .proposal[data-vim-active], .activity-row[data-vim-active],
               .account-list .panel[data-vim-active],
               .composer > summary[data-vim-active] {
                 background: var(--cursor-tint);
                 outline: none;
                 position: relative;
               }
               .stack-row[data-vim-active]::before,
               .proposal[data-vim-active]::before,
               .activity-row[data-vim-active]::before,
               .account-list .panel[data-vim-active]::before,
               .composer > summary[data-vim-active]::before {
                 background: var(--cursor);
                 content: "";
                 inset: .85rem auto .85rem .45rem;
                 position: absolute;
                 width: 1px;
               }
               /* Edge-to-edge rows have no padding of their own, so the band
                  bleeds into the gutter until their text sits as deep inside
                  it as it does in a list (1.1rem), and the rule keeps its
                  place .45rem in from the band's edge. Two offset shadows
                  widen the band without touching the dividers above and
                  below. */
               .account-list .panel[data-vim-active] {
                 box-shadow: -1.15rem 0 0 var(--cursor-tint),
                   1.15rem 0 0 var(--cursor-tint);
               }
               .account-list .panel[data-vim-active]::before { left: -.7rem; }
               .composer > summary[data-vim-active] {
                 box-shadow: -1.1rem 0 0 var(--cursor-tint),
                   1.1rem 0 0 var(--cursor-tint);
               }
               .composer > summary[data-vim-active]::before { left: -.65rem; }
               .activity-row[data-vim-active] {
                 box-shadow: -.6rem 0 0 var(--cursor-tint),
                   .6rem 0 0 var(--cursor-tint);
               }
               .activity-row[data-vim-active]::before { left: -.15rem; }
               .vim-chord {
                 backdrop-filter: blur(12px);
                 -webkit-backdrop-filter: blur(12px);
                 background: var(--ink);
                 border: 1px solid var(--line-strong);
                 border-radius: var(--r-control);
                 bottom: 1.25rem;
                 color: var(--bg);
                 font-family: var(--font-mono);
                 font-size: .75rem;
                 left: 50%;
                 max-width: calc(100vw - 2rem);
                 padding: .55rem .75rem;
                 position: fixed;
                 transform: translateX(-50%);
                 white-space: nowrap;
                 z-index: 80;
               }
               @container (max-width: 44rem) {
                 .ai-form-row {
                   grid-template-columns: repeat(2, minmax(0, 1fr));
                 }
                 .ai-form-row > label:nth-child(2) {
                   grid-column: 1 / -1;
                   grid-row: 1;
                 }
                 .ai-form-row > label:nth-child(1) {
                   grid-column: 1;
                   grid-row: 2;
                 }
                 .ai-form-row > label:nth-child(3) {
                   grid-column: 2;
                   grid-row: 2;
                 }
               }
               @container (max-width: 30rem) {
                 .ai-form-row { grid-template-columns: 1fr; }
                 .ai-form-row > * {
                   grid-column: 1 !important;
                   grid-row: auto !important;
                 }
               }
               @media (prefers-reduced-motion: reduce) {
                 .thinking-dots span { animation: none; opacity: .55; transform: none; }
               }
               @media (max-width: 850px) {
                 .app-shell { grid-template-columns: 12.5rem minmax(0, 1fr); }
                 .content { padding-left: 2rem; padding-right: 2rem; }
               }
               @media (max-width: 650px) {
                 * { -webkit-tap-highlight-color: transparent; }
                 html { font-size: 16px; }
                 body { overscroll-behavior-y: none; }
                 .app-shell {
                   display: block;
                   min-height: 100dvh;
                   padding-bottom: calc(4.45rem + env(safe-area-inset-bottom));
                 }
                 .sidebar { display: contents; }
                 .brand {
                   align-items: center;
                   backdrop-filter: blur(18px);
                   -webkit-backdrop-filter: blur(18px);
                   background: var(--chrome);
                   border-bottom: 1px solid var(--line);
                   display: flex;
                   height: calc(3.65rem + env(safe-area-inset-top));
                   justify-content: space-between;
                   left: 0;
                   padding: calc(.7rem + env(safe-area-inset-top)) 1rem .7rem;
                   position: fixed;
                   right: 0;
                   top: 0;
                   z-index: 30;
                 }
                 .primary-nav {
                   backdrop-filter: blur(18px);
                   -webkit-backdrop-filter: blur(18px);
                   background: var(--chrome);
                   border: 0;
                   border-top: 1px solid var(--line);
                   bottom: 0;
                   display: grid;
                   grid-template-columns: repeat(4, minmax(0, 1fr));
                   left: 0;
                   padding-bottom: env(safe-area-inset-bottom);
                   position: fixed;
                   right: 0;
                   z-index: 30;
                 }
                 .nav-link {
                   border: 0;
                   border-right: 1px solid var(--line);
                   color: var(--muted);
                   display: flex;
                   flex-wrap: wrap;
                   gap: .25rem;
                   justify-content: center;
                   min-height: 4.4rem;
                   padding: .72rem .25rem .62rem;
                   position: relative;
                 }
                 .nav-link:last-child { border-right: 0; }
                 .nav-link.active {
                   background: var(--surface);
                   box-shadow: inset 0 2px 0 var(--ink);
                 }
                 .nav-count { font-size: .75rem; line-height: 1; }
                 .nav-label { gap: .3rem; }
                 .nav-label > span { font-size: .88rem; }
                 .sidebar-foot { display: none; }
                 .workspace { min-height: 100dvh; }
                 .request-status { position: fixed; z-index: 40; }
                 .content {
                   max-width: none;
                   padding: calc(5rem + env(safe-area-inset-top)) 1rem
                     calc(6.5rem + env(safe-area-inset-bottom));
                 }
                 .page-head {
                   align-items: end;
                   gap: 1rem;
                   margin-bottom: 1.25rem;
                   padding-bottom: 1.1rem;
                 }
                 .page-copy { gap: .35rem; min-width: 0; }
                 .page-copy .muted { font-size: .9rem; }
                 h2 { font-size: 1rem; }
                 .meta { font-size: .75rem; }
                 button, .button {
                   font-size: .88rem;
                   min-height: 3rem;
                   touch-action: manipulation;
                 }
                 input, textarea, select {
                   font-size: 1rem;
                   min-height: 3rem;
                   padding: .8rem .85rem;
                 }
                 textarea { min-height: 8.5rem; }
                 form { gap: 1rem; }
                 label { font-size: .875rem; gap: .45rem; }
                 .stack-list { overflow: clip; }
                 .stack-link { min-height: 4.9rem; padding: 1rem; }
                 .stack-name { gap: .22rem; }
                 .row-end { font-size: .75rem; }
                 .two { grid-template-columns: 1fr; }
                 .flash {
                   font-size: .875rem; margin-bottom: 1rem;
                   padding: .75rem .85rem;
                 }
                 .review-done { padding: 3.2rem .5rem 1rem; }
                 details.reveal > summary {
                   min-height: 3.4rem;
                   padding: 1rem;
                   touch-action: manipulation;
                 }
                 .breadcrumb {
                   display: block;
                   margin-bottom: .8rem;
                   overflow: hidden;
                   text-overflow: ellipsis;
                   white-space: nowrap;
                 }
                 .action-row { width: 100%; }
                 .action-row form, .action-row button { width: 100%; }
                 .ai-form-row { grid-template-columns: 1fr; }
                 .ai-diff { grid-template-columns: 1fr; }
                 .capture-head { padding: 1rem; }
                 .proposal { padding: 1rem; }
                 .proposal-head { display: grid; gap: .6rem; }
                 .decision-row {
                   display: grid;
                   grid-template-columns: 1fr 1fr;
                   width: 100%;
                 }
                 .decision-row form, .decision-row button { width: 100%; }
                 .vim-chord { display: none; }
               }
               @media (max-width: 430px) {
                 .item-list { grid-template-columns: 1fr; }
               }
               '''
        ;style:'''
               .context-panel {
                 background: var(--surface);
                 border: 1px solid var(--line);
                 border-radius: var(--r-panel);
                 min-width: 0;
                 overflow: hidden;
               }
               .context-panel[open] { border-color: var(--line-strong); }
               .context-summary {
                 align-items: center;
                 cursor: pointer;
                 display: flex;
                 gap: 1rem;
                 justify-content: space-between;
                 list-style: none;
                 min-height: 3.4rem;
                 padding: .8rem 1rem;
               }
               .context-summary::-webkit-details-marker,
               .context-add > summary::-webkit-details-marker {
                 display: none;
               }
               .context-summary-copy {
                 display: grid;
                 gap: .18rem;
                 min-width: 0;
               }
               .context-title {
                 font-size: .9rem;
                 font-weight: 650;
                 letter-spacing: -.01em;
               }
               .context-purpose {
                 color: var(--muted);
                 font-size: .76rem;
                 line-height: 1.4;
               }
               .context-count {
                 color: var(--muted);
                 flex: none;
                 font-size: .75rem;
                 font-variant-numeric: tabular-nums;
               }
               .context-body {
                 border-top: 1px solid var(--line);
                 display: grid;
                 gap: 1rem;
                 padding: 1rem;
               }
               .context-list { display: grid; }
               .context-source {
                 align-items: start;
                 display: flex;
                 gap: .8rem;
                 justify-content: space-between;
                 min-width: 0;
                 padding: .72rem 0;
               }
               .context-source + .context-source {
                 border-top: 1px solid var(--line);
               }
               .context-source-copy { display: grid; gap: .3rem; min-width: 0; }
               .context-source-head {
                 align-items: baseline;
                 display: flex;
                 flex-wrap: wrap;
                 gap: .45rem;
               }
               .context-source-title {
                 font-size: .875rem;
                 font-weight: 650;
                 overflow-wrap: anywhere;
               }
               .context-kind, .context-scope {
                 color: var(--muted);
                 font-size: .75rem;
                 text-transform: uppercase;
               }
               .context-locator {
                 color: var(--muted);
                 font-size: .75rem;
                 line-height: 1.4;
                 overflow-wrap: anywhere;
               }
               .context-source-status {
                 color: var(--muted);
                 font-size: .75rem;
                 line-height: 1.4;
               }
               .context-source-status[data-status="ready"] { color: var(--ok); }
               .context-source-status[data-status="working"],
               .context-source-status[data-status="pending"] {
                 color: var(--warn);
               }
               .context-source-status[data-status="failed"],
               [data-context-file-status][data-state="error"] {
                 color: var(--danger);
               }
               .context-source-actions {
                 align-items: center;
                 display: flex;
                 flex: none;
                 gap: .4rem;
               }
               .context-source-actions button {
                 min-height: 2rem;
                 padding: .35rem .55rem;
               }
               .icon-button {
                 align-items: center;
                 background: var(--surface-2);
                 border: 1px solid var(--line);
                 border-radius: var(--r-control);
                 color: var(--muted);
                 cursor: pointer;
                 display: inline-flex;
                 font: inherit;
                 font-size: .9rem;
                 justify-content: center;
                 line-height: 1;
                 min-height: 2rem;
                 min-width: 2rem;
                 padding: 0;
               }
               .icon-button:focus-visible {
                 outline: 2px solid var(--danger);
                 outline-offset: 1px;
               }
               .context-members {
                 border-top: 1px dashed var(--line);
                 margin-top: .5rem;
                 padding-top: .45rem;
               }
               .context-members-summary {
                 color: var(--muted);
                 cursor: pointer;
                 font-size: .75rem;
                 list-style: none;
               }
               .context-member-list {
                 display: grid;
                 gap: .2rem;
                 margin-top: .45rem;
                 max-height: 14rem;
                 overflow-y: auto;
               }
               .context-member {
                 align-items: center;
                 display: flex;
                 gap: .5rem;
                 justify-content: space-between;
                 min-width: 0;
               }
               .context-member-path {
                 color: var(--muted);
                 font-family: var(--font-mono);
                 font-size: .75rem;
                 overflow-wrap: anywhere;
               }
               .context-member-on {
                 color: var(--ok);
                 flex: none;
                 font-size: .75rem;
               }
               .context-empty {
                 color: var(--muted);
                 font-size: .78rem;
                 line-height: 1.5;
                 padding: .2rem 0;
               }
               .context-add { border-top: 1px solid var(--line); }
               .context-add > summary {
                 cursor: pointer;
                 font-size: .875rem;
                 font-weight: 650;
                 list-style: none;
                 padding: .75rem 0 0;
               }
               .context-form { display: grid; gap: .8rem; padding-top: .9rem; }
               .context-type-row {
                 align-items: end;
                 display: grid;
                 gap: .65rem;
                 grid-template-columns: minmax(8rem, .7fr) minmax(0, 1.3fr);
               }
               .context-fields { display: grid; gap: .65rem; }
               .context-fields textarea { min-height: 6rem; }
               .context-file-input {
                 border: 1px dashed var(--line-strong);
                 border-radius: var(--r-panel);
                 display: grid;
                 gap: .45rem;
                 padding: .75rem;
               }
               .context-file-input input[type="file"] {
                 border: 0;
                 min-height: 0;
                 padding: 0;
               }
               .clay-picker { font-size: .875rem; margin-top: .2rem; }
               .clay-recents {
                 display: flex;
                 flex-wrap: wrap;
                 gap: .35rem .7rem;
                 margin: .3rem 0;
               }
               .clay-remote {
                 border-top: 1px dashed var(--line);
                 margin-top: .6rem;
                 padding-top: .6rem;
               }
               .context-stale {
                 color: var(--muted);
                 display: block;
                 font-size: .75rem;
                 font-style: italic;
                 margin-top: .15rem;
               }
               .clay-remote-loading p { margin: .3rem 0; }
               .clay-results {
                 list-style: none;
                 margin: .3rem 0 0;
                 padding: 0;
               }
               .clay-results li { margin: .12rem 0; }
               .clay-results a { text-decoration: none; }
               .clay-results-meta { color: var(--muted); font-size: .75rem; }
               a.clay-file.clay-dir { color: var(--ink); font-weight: 600; }
               #clay-results-box { max-height: 16rem; overflow-y: auto; }
               .clay-search {
                 align-items: end;
                 display: flex;
                 flex-wrap: wrap;
                 gap: .55rem;
               }
               .clay-search label { display: grid; gap: .2rem; }
               a.clay-file {
                 color: var(--muted);
                 font-family: var(--font-mono);
                 font-size: .78rem;
               }
               .context-file-input input[type="file"]::file-selector-button {
                 background: var(--surface-2);
                 border: 1px solid var(--line);
                 border-radius: var(--r-control);
                 color: var(--ink);
                 cursor: pointer;
                 font: inherit;
                 margin-right: .6rem;
                 padding: .45rem .6rem;
               }
               [data-context-file-status] {
                 color: var(--muted);
                 font-size: .75rem;
                 line-height: 1.4;
                 min-height: 1rem;
               }
               .context-picker {
                 border: 0;
                 border-top: 1px solid var(--line);
                 display: grid;
                 gap: .55rem;
                 margin: 0;
                 min-width: 0;
                 padding: .75rem 0 0;
               }
               .context-picker legend {
                 color: var(--muted);
                 font-size: .75rem;
                 padding: 0 .35rem 0 0;
               }
               .context-choice-list {
                 display: flex;
                 flex-wrap: wrap;
                 gap: .4rem;
               }
               .context-choice {
                 align-items: center;
                 border: 1px solid var(--line);
                 border-radius: var(--r-pill);
                 color: var(--muted);
                 cursor: pointer;
                 display: inline-flex;
                 font-family: inherit;
                 font-size: .75rem;
                 gap: .4rem;
                 line-height: 1.2;
                 padding: .38rem .55rem;
               }
               .context-choice:has(input:checked) {
                 background: var(--surface-2);
                 border-color: var(--line-strong);
                 color: var(--ink);
               }
               .context-choice input {
                 accent-color: var(--focus);
                 min-height: 0;
                 padding: 0;
                 width: auto;
               }
               .context-choice .context-scope { font-size: .75rem; }
               @media (max-width: 650px) {
                 .context-summary { min-height: 3.8rem; padding: .85rem 1rem; }
                 .context-body { padding: 1rem; }
                 .context-source { display: grid; justify-content: stretch; }
                 .context-source-actions { justify-content: end; width: 100%; }
                 .context-type-row { grid-template-columns: 1fr; }
               }
               .app-menu-button { display: none; }
               @media (min-width: 651px) {
                 .utility-nav[popover] {
                   position: static;
                   display: grid;
                   inset: auto;
                   margin: 2rem 0 0;
                   padding: 0;
                   border: none;
                   width: auto;
                   background: transparent;
                   color: inherit;
                 }
               }
               .utility-nav {
                 display: grid;
                 gap: .25rem;
                 margin-top: 2rem;
               }
               .utility-nav a {
                 border-radius: var(--r-control);
                 color: var(--muted);
                 font-size: .875rem;
                 min-height: 2.75rem;
                 padding: .7rem .75rem;
                 text-decoration: none;
               }
               .utility-nav a[aria-current="page"] {
                 background: var(--surface);
                 color: var(--ink);
               }
               .utility-nav a[aria-current="page"] { font-weight: 650; }
               .key-hint-button {
                 align-items: center;
                 background: transparent;
                 border: 0;
                 border-radius: var(--r-control);
                 color: var(--muted);
                 cursor: pointer;
                 display: none;
                 font: inherit;
                 font-size: .875rem;
                 gap: .5rem;
                 padding: .45rem .6rem;
                 text-align: left;
               }
               .quiet-link { color: var(--muted); text-underline-offset: .2em; }
               .disclosure-body {
                 display: grid;
                 gap: 1rem;
                 min-width: 0;
                 padding: .25rem 0 1.25rem;
               }
               .disclosure-body > p { max-width: 68ch; }
               .disclosure-body form > button { justify-self: start; }
               .technical { color: var(--muted); min-width: 0; }
               .technical > summary {
                 cursor: pointer;
                 font-size: .8125rem;
                 min-height: 2.75rem;
                 padding: .8rem 0;
               }
               .technical dl { margin: 0; }
               .technical dd { margin: .25rem 0 0; }
               .technical .proposal-answer { font-size: .8125rem; }
               .technical .disclosure-body { padding-top: .5rem; }
               .data-grid {
                 display: grid;
                 gap: 1rem 2rem;
                 grid-template-columns: repeat(2, minmax(0, 1fr));
               }
               .data-grid dt { font-size: .8125rem; }
               .data-grid dd {
                 color: var(--ink);
                 font-family: var(--font-mono);
                 font-size: .75rem;
                 line-height: 1.6;
                 overflow-wrap: anywhere;
               }
               .activity-section { margin-top: 1rem; }
               .lookup-result > h2 { margin-bottom: 1rem; }
               .activity-row { border-bottom: 1px solid var(--line); min-width: 0; }
               .activity-row > summary {
                 align-items: baseline;
                 cursor: pointer;
                 display: grid;
                 gap: 1rem;
                 grid-template-columns: minmax(0, 1fr) auto;
                 list-style: none;
                 padding: .875rem .25rem;
               }
               .activity-row > summary::-webkit-details-marker { display: none; }
               .activity-copy { display: grid; gap: .35rem; min-width: 0; }
               .activity-copy strong { font-size: .9375rem; font-weight: 650; }
               .activity-description { color: var(--muted); font-size: .875rem; line-height: 1.55; max-width: 65ch; }
               .activity-day { margin: 1.5rem 0 .25rem; color: var(--muted); font-size: .875rem; }
               .activity-state { color: var(--muted); font-size: .875rem; text-align: end; }
               .activity-state .attention { color: var(--warn); font-weight: 650; margin-inline-end: .75rem; }
               .activity-detail { display: grid; gap: .75rem; padding: 0 .5rem 1rem; }
               .activity-search { margin-top: 2.5rem; }
               .activity-page > details.reveal > summary,
               .settings-section > details.reveal > summary { padding-left: 0; padding-right: 0; }
               .lookup-result { display: grid; gap: .75rem; margin-bottom: 2.5rem; }
               .empty-state { display: grid; gap: .75rem; line-height: 1.6; padding: 2rem 0; }
               .inbox-empty { padding: 1rem 0 2.5rem; }
               .inbox-compose { display: grid; gap: 0; margin-top: .5rem; }
               .composer { border-top: 1px solid var(--line); min-width: 0; }
               .composer:last-child { border-bottom: 1px solid var(--line); }
               .composer > summary {
                 cursor: pointer;
                 display: grid;
                 gap: .3rem;
                 grid-template-columns: minmax(0, 1fr) auto;
                 list-style: none;
                 padding: 1.3rem 0;
               }
               .composer > summary::-webkit-details-marker { display: none; }
               .composer > summary::after {
                 border-bottom: 1.5px solid currentColor;
                 border-right: 1.5px solid currentColor;
                 content: "";
                 grid-column: 2;
                 grid-row: 1 / 3;
                 height: .5rem;
                 margin: .35rem .5rem 0 1rem;
                 transform: rotate(45deg);
                 transition: transform 160ms ease-out;
                 width: .5rem;
               }
               .composer[open] > summary::after { transform: rotate(225deg); }
               .composer > summary strong { font-size: 1rem; font-weight: 650; }
               .composer > .disclosure-body { max-width: 44rem; padding-bottom: 1.75rem; }
               .composer .command-form { border: 0; padding: 0; }
               .composer[open] + .composer { margin-top: .75rem; }
               .completed-history { margin-top: 3rem; }
               .capture { border-radius: var(--r-panel); }
               .capture-head { gap: 1rem; }
               .capture-head h3 { font-size: 1.125rem; line-height: 1.35; }
               .capture-meta { font-family: inherit; font-size: .8125rem; line-height: 1.5; }
               .capture-workflow { display: grid; gap: 1rem; padding: 1.25rem; }
               .capture-workflow > .context-panel { background: transparent; border-width: 1px 0; border-radius: 0; }
               .capture-workflow > .context-panel .context-summary { padding-left: 0; padding-right: 0; }
               .capture-workflow > .context-panel .context-body { padding-left: 0; padding-right: 0; }
               .capture .pill { flex: none; white-space: normal; }
               .effect-preview { display: grid; gap: 1rem; }
               .diff-list { display: grid; gap: 1.25rem; }
               .diff-row { border-top: 1px solid var(--line); padding-top: 1rem; }
               .diff-row > h4 { font-size: .875rem; margin-bottom: .75rem; }
               .diff-columns { display: grid; gap: 1rem; grid-template-columns: repeat(auto-fit, minmax(min(100%, 15rem), 1fr)); }
               .diff-version { background: var(--surface-2); display: grid; gap: .75rem; min-width: 0; padding: 1rem; }
               .diff-version > div { display: grid; gap: .4rem; }
               .diff-label { color: var(--muted); font-size: .8125rem; font-weight: 600; }
               .readable-text, .proposal-answer { line-height: 1.65; overflow-wrap: anywhere; white-space: pre-wrap; }
               .source-summary-list { display: grid; gap: .75rem; list-style: none; margin: 0; padding: 0; }
               .source-summary-list li { display: flex; flex-wrap: wrap; gap: .5rem 1rem; justify-content: space-between; }
               .request-sources .disclosure-body { padding: 0 1rem 1rem; }
               .history-entry { border-bottom: 1px solid var(--line); display: grid; gap: .5rem; padding: .75rem 0; }
               .work-status { align-items: center; display: flex; flex-wrap: wrap; gap: .75rem 1rem; line-height: 1.6; }
               .work-status > p { flex-basis: 100%; }
               .work-status > a { font-size: .8125rem; }
               .settings-section { display: grid; gap: .5rem; margin-bottom: 2rem; }
               .settings-section > h2 { font-size: 1.125rem; }
               .settings-page > h2 { font-size: 1.125rem; margin-bottom: .5rem; }
               .lookup-result h3 { overflow-wrap: anywhere; }
               .account-list { display: grid; gap: 0; }
               .account-list article {
                 background: transparent;
                 border: 0;
                 border-bottom: 1px solid var(--line);
                 border-radius: 0;
                 display: grid;
                 gap: .6rem;
                 padding: .875rem 0;
               }
               .account-list article > form { justify-items: start; }
               .account-list article > h3 { font-size: 1rem; }
               .settings-page .login-panel { margin-top: 0; }
               .proposal-conflict { font-size: .875rem; line-height: 1.6; }
               .proposal .decision-row { align-items: end; }
               .task-sources { background: transparent; border: 0; border-radius: 0; box-shadow: none; }
               .task-sources > summary, .task-sources > .disclosure-body { padding-left: 0; padding-right: 0; }
               .capture-workflow legend { font-family: inherit; font-size: .875rem; letter-spacing: 0; text-transform: none; }
               button:disabled { cursor: not-allowed; opacity: .55; }
               @media (max-width: 650px) {
                 .app-menu-button {
                   position: fixed;
                   top: calc(.4rem + env(safe-area-inset-top));
                   right: .75rem;
                   z-index: 31;
                   display: flex;
                 }
                 .utility-nav {
                   position: fixed;
                   inset: calc(3.5rem + env(safe-area-inset-top)) .75rem auto auto;
                   margin: 0;
                   padding: .25rem;
                   background: var(--card);
                   border: 1px solid var(--edge);
                   border-radius: var(--r-panel);
                   min-width: 10rem;
                 }
                 .utility-nav:not(:popover-open) { display: none; }
                 .utility-nav a { display: block; }
                 /* The page gutter is 1rem here and the summary loses its
                    padding, so the band fills the gutter exactly. */
                 .composer > summary[data-vim-active],
                 .activity-row[data-vim-active] {
                   box-shadow: -1rem 0 0 var(--cursor-tint),
                     1rem 0 0 var(--cursor-tint);
                 }
                 .composer > summary[data-vim-active]::before,
                 .activity-row[data-vim-active]::before { left: -.55rem; }
                 .activity-detail { padding-left: 0; padding-right: 0; }
                 .data-grid { grid-template-columns: minmax(0, 1fr); }
                 .capture-head { flex-wrap: wrap; }
                 .capture-head > .capture-copy { flex: 1 1 14rem; }
                 .capture-workflow { padding: 1rem; }
                 .request-sources .disclosure-body { padding-left: 0; padding-right: 0; }
                 .composer > .disclosure-body { padding-bottom: 1.25rem; }
                 .inbox-empty { padding-top: .5rem; }
               }
               @media (prefers-reduced-motion: reduce) {
                 .composer > summary::after { transition: none; }
               }
               '''
        ;style:'''
               @media (hover: hover) and (pointer: fine) {
                 button:hover, .button:hover { filter: invert(12%); }
                 input:hover, textarea:hover, select:hover {
                   border-color: var(--ink);
                 }
                 .nav-link:hover {
                   background: var(--surface);
                   color: var(--ink);
                 }
                 .nav-link:hover .nav-key {
                   border-color: var(--line-strong);
                   color: var(--muted);
                 }
                 .stack-link:hover { background: var(--surface-2); }
                 .breadcrumb:hover { color: var(--ink); }
                 .item-summary:hover { background: var(--surface-2); }
                 .context-summary:hover, .context-add > summary:hover {
                   background: var(--surface-2);
                 }
                 .icon-button:hover {
                   border-color: var(--danger);
                   color: var(--danger);
                 }
                 .context-members-summary:hover {
                   color: var(--ink);
                 }
                 .clay-results a:hover { text-decoration: underline; }
                 .utility-nav a:hover {
                   background: var(--surface);
                   color: var(--ink);
                 }
                 .key-hint-button:hover { background: var(--surface); color: var(--ink); }
                 .quiet-link:hover { color: var(--ink); }
                 .activity-row > summary:hover { background: var(--surface-2); }
               }
               @media (pointer: coarse) {
                 input, textarea, select { font-size: 1rem; }
                 button, .button, .context-source-actions button, .icon-button,
                 .breadcrumb, summary { min-height: 2.75rem; }
                 .icon-button { min-width: 2.75rem; }
               }
               .skip { position: fixed; top: -10rem; left: 1rem; z-index: 50; }
               .skip:focus { top: 1rem; }
               .poll-region { overflow-anchor: none; }
               '''
        ;style:'''
               h1, h2, h3, h4 { text-wrap: balance; }
               p, .review-prompt, .review-answer, .prompt, .answer { text-wrap: pretty; }
               h1, .stack-name h2, .item-title, .review-title, .prompt, .answer {
                 font-family: var(--font-card);
                 font-optical-sizing: auto;
               }
               .stack-name h2, .review-title, .item-title { font-size: 1.125rem; }
               #review-count { color: var(--accent); font-weight: 650; }
               kbd { font-family: var(--font-ui); }
               code, pre { font-family: var(--font-mono); }
               ::placeholder { color: var(--muted); opacity: 1; }
               '''
        ;style:'''
               .review-session { margin: 0 auto; max-width: 45rem; }
               .session-bar { display: flex; gap: .5rem; align-items: baseline; }
               .session-title { line-height: 1.2; }
               .session-tally { color: var(--muted); font-size: 1rem; }
               .session-progress {
                 height: 3px;
                 margin: .625rem 0 1rem;
                 background: var(--line);
               }
               .session-progress-fill {
                 height: 100%;
                 background: var(--accent);
                 transform-origin: left;
                 transform: scaleX(0);
                 transition: transform 200ms var(--ease-out);
               }
               @starting-style {
                 .session-progress-fill { transform: scaleX(var(--from, 0)) !important; }
               }
               .review-card {
                 --dock-h: 4.5rem;
                 display: grid;
                 grid-template-rows: auto minmax(0, 1fr) minmax(0, 1.3fr);
                 height: max(22rem, min(34rem, 100dvh - 12rem));
                 background: var(--card);
                 border: 0;
                 border-radius: var(--r-card);
                 box-shadow: var(--shadow-card);
                 overflow-wrap: anywhere;
               }
               .review-origin {
                 display: flex;
                 align-items: baseline;
                 justify-content: space-between;
                 gap: 1rem;
                 max-height: 4.75rem;
                 overflow: auto;
                 padding: 1.25rem 1.5rem .25rem;
               }
               .review-stack { color: var(--muted); font-size: .875rem; text-align: end; }
               .review-prompt, .review-answer {
                 overflow: auto;
                 overscroll-behavior: contain;
                 padding: 1rem 1.5rem;
                 scrollbar-width: thin;
                 scrollbar-color: var(--edge) transparent;
                 white-space: pre-wrap;
                 text-align: start;
               }
               .review-prompt {
                 display: grid;
                 align-content: safe center;
                 font: clamp(1.375rem, 1.1rem + 1.2vw, 1.875rem)/1.4 var(--font-card);
                 font-optical-sizing: auto;
               }
               .flip { position: relative; border-top: 1px solid var(--line); }
               .flip-bar, .grade-row {
                 position: absolute;
                 inset: auto .5rem .5rem;
                 height: var(--dock-h);
               }
               .flip-bar {
                 display: flex;
                 align-items: center;
                 justify-content: center;
                 gap: .6rem;
                 cursor: pointer;
                 border-radius: var(--r-control);
                 background: var(--accent);
                 color: var(--on-accent);
                 font-weight: 650;
                 list-style: none;
                 text-decoration: none;
               }
               .flip-bar::-webkit-details-marker, .assistant-bar::-webkit-details-marker { display: none; }
               .flip-hide, details.flip[open] .flip-show, html.kb details.flip[open] .flip-bar .key-hint { display: none; }
               details.flip[open] .flip-hide { display: inline; }
               :is(details.flip[open], .cloze[data-shown]) .flip-bar {
                 inset: 0 .5rem auto auto;
                 height: 2.75rem;
                 padding-inline: .75rem;
                 font-size: .875rem;
                 font-weight: 500;
                 background: transparent;
                 color: var(--muted);
               }
               .review-answer {
                 position: absolute;
                 inset: 2.75rem 0 calc(var(--dock-h) + .5rem);
                 padding-top: 0;
                 font: 1.125rem/1.6 var(--font-card);
               }
               .grade-row {
                 display: grid;
                 grid-template-columns: repeat(4, minmax(0, 1fr));
                 gap: .5rem;
               }
               .grade-btn {
                 position: relative;
                 display: grid;
                 align-content: center;
                 gap: .2rem;
                 padding: .25rem;
                 border-color: var(--line);
                 background: var(--card);
                 color: var(--ink);
                 font-size: .9375rem;
               }
               .grade-good { background: var(--accent); color: var(--on-accent); border-color: transparent; }
               .interval { font-size: .8125rem; font-weight: 500; color: var(--muted); }
               .grade-good .interval, .grade-good .key-hint, .flip-bar .key-hint { color: inherit; }
               .grade-btn .key-hint { position: absolute; top: .4rem; right: .4rem; }
               .grade-good .key-hint, .flip-bar .key-hint { border-color: currentColor; }
               .assistant-bar {
                 display: flex;
                 align-items: center;
                 justify-content: center;
                 gap: .75rem;
                 min-height: 2.75rem;
                 margin-top: .5rem;
                 cursor: pointer;
                 color: var(--muted);
                 text-decoration: none;
                 list-style: none;
                 font-size: .9375rem;
               }
               .assistant-body { padding-block: 1rem; }
               .assistant-body .ai-card { border: 0; padding: 0; margin: 0; }
               @media (max-width: 920px) { html.kb .grade-btn .key-hint { display: none; } }
               @media (max-width: 650px) {
                 .review-card {
                   --dock-h: 4rem;
                   height: max(22rem, 100dvh - 13.9rem - env(safe-area-inset-top) - env(safe-area-inset-bottom));
                 }
                 .grade-row { gap: .25rem; }
                 .review-origin, .review-prompt, .review-answer { padding-inline: 1rem; }
                 .review-origin { flex-direction: column; gap: .2rem; padding-top: 1rem; }
                 .review-stack { text-align: start; }
               }
               @media (hover: hover) and (pointer: fine) {
                 details.flip:not([open]) > .flip-bar:hover, .cloze:not([data-shown]) > .flip-bar:hover, .grade-good:hover { filter: brightness(1.12); }
                 details.flip[open] > .flip-bar:hover, .cloze[data-shown] > .flip-bar:hover, .assistant-bar:hover { color: var(--ink); }
                 .grade-btn:not(.grade-good):hover { background: var(--surface-2); filter: none; }
               }
               button, .button { transition: transform 120ms var(--ease-out); }
               button:active, .button:active { transform: scale(.97); }
               .review-answer { transition: opacity 160ms var(--ease-out), transform 160ms var(--ease-out); }
               .grade-row { transition: opacity 120ms var(--ease-out); }
               .flip::details-content { transition: content-visibility 160ms allow-discrete; }
               details.flip:not([open]) .review-answer { opacity: 0; transform: translateY(4px); }
               details.flip:not([open]) .grade-row { opacity: 0; pointer-events: none; }
               @starting-style {
                 .flip[open] .review-answer { opacity: 0; transform: translateY(4px); }
                 .flip[open] .grade-row { opacity: 0; }
               }
               html[data-kbd] .review-answer, html[data-kbd] .grade-row,
               html[data-kbd] .flip::details-content { transition: none; }
               [data-finished] .done-block { transition: opacity 240ms var(--ease-out), transform 240ms var(--ease-out); }
               @starting-style {
                 [data-finished] .done-block { opacity: 0; transform: translateY(8px); }
               }
               @media (prefers-reduced-motion: reduce) {
                 button:active, .button:active, .review-answer, [data-finished] .done-block { transform: none !important; }
                 button, .button, .session-progress-fill, .flip::details-content { transition: none; }
                 .review-answer, [data-finished] .done-block { transition: opacity 120ms; }
               }
               '''
        ;style:'''
               .pile[data-ink="moss"] { --edge-ink: #6B7D4F; }
               .pile[data-ink="indigo"] { --edge-ink: #4A5590; }
               .pile[data-ink="plum"] { --edge-ink: #7A4F6E; }
               .pile[data-ink="ochre"] { --edge-ink: #A87D2E; }
               .pile[data-ink="teal"] { --edge-ink: #3F7A78; }
               .pile[data-ink="brick"] { --edge-ink: #9C4F3C; }
               @media (prefers-color-scheme: dark) {
                 .pile[data-ink="moss"] { --edge-ink: #8FA36D; }
                 .pile[data-ink="indigo"] { --edge-ink: #8590CC; }
                 .pile[data-ink="plum"] { --edge-ink: #B285A6; }
                 .pile[data-ink="ochre"] { --edge-ink: #D1A65A; }
                 .pile[data-ink="teal"] { --edge-ink: #6FB0AD; }
                 .pile[data-ink="brick"] { --edge-ink: #CF826D; }
               }
               .library-head, .library-actions, .creation header, .address summary {
                 display: flex;
                 align-items: center;
                 gap: .75rem;
                 flex-wrap: wrap;
               }
               .library-head { border: 0; padding: 0; }
               .library-actions { gap: .5rem; }
               .piles { display: grid; gap: 1.25rem; }
               .pile { position: relative; isolation: isolate; padding-bottom: 6px; min-width: 0; }
               .pile::before, .pile::after {
                 content: "";
                 position: absolute;
                 inset: auto .5rem 3px;
                 height: 1rem;
                 border-radius: 0 0 var(--r-panel) var(--r-panel);
                 background: var(--edge-ink);
                 z-index: -1;
               }
               .pile::before { border-bottom: 1px solid var(--bg); }
               .pile::after { inset: auto 1rem 0; z-index: -2; }
               .pile .stack-link {
                 background: var(--card);
                 border: 1px solid var(--line);
                 border-radius: var(--r-panel);
                 padding: 1.15rem 1.25rem;
                 overflow-wrap: anywhere;
               }
               .stack-name h2 { font-size: 1.25rem; }
               .stack-facts { display: flex; flex-wrap: wrap; gap: .25rem .75rem; color: var(--muted); font-size: .875rem; }
               .due { color: var(--accent); font-weight: 650; }
               .pile progress {
                 appearance: none;
                 border: 0;
                 background: var(--line);
                 width: min(22%, 9rem);
                 height: 3px;
                 flex: none;
               }
               .pile progress::-webkit-progress-bar { background: var(--line); }
               .pile progress::-webkit-progress-value { background: var(--accent); }
               .pile progress::-moz-progress-bar { background: var(--accent); }
               @media (hover: hover) and (pointer: fine) {
                 .pile .stack-link:hover { border-color: var(--edge); }
               }
               .library-head [popovertarget] { anchor-name: --create; }
               .creation {
                 position: fixed;
                 inset: 7rem max(2rem, (100vw - 76rem) / 2) auto auto;
                 margin: 0;
                 color: var(--ink);
                 width: min(24rem, 94vw);
                 max-height: 80dvh;
                 padding: 1.25rem;
                 background: var(--card);
                 border: 1px solid var(--edge);
                 border-radius: var(--r-panel);
                 transform-origin: top right;
                 opacity: 0;
                 transform: scale(.97);
                 transition: opacity 120ms, transform 120ms var(--ease-out),
                   display 120ms allow-discrete, overlay 120ms allow-discrete;
               }
               @supports (top: anchor(bottom)) {
                 .creation {
                   position-anchor: --create;
                   top: calc(anchor(bottom) + .5rem);
                   right: max(1rem, anchor(right));
                   position-try-fallbacks: flip-inline;
                 }
               }
               .creation:popover-open { opacity: 1; transform: none; transition-duration: 160ms; }
               @starting-style { .creation:popover-open { opacity: 0; transform: scale(.97); } }
               .creation header { justify-content: space-between; margin-bottom: 1rem; }
               .creation .two { grid-template-columns: 1fr; }
               .address { min-width: 0; }
               .address summary { justify-content: space-between; cursor: pointer; font-size: .875rem; }
               .address summary span { text-decoration: underline; text-underline-offset: .18em; }
               .address output { overflow-wrap: anywhere; color: var(--muted); font: .8125rem var(--font-mono); }
               .address label { margin-top: .5rem; }
               @media (max-width: 650px) {
                 .library-actions > * { padding-inline: .65rem; }
                 .creation {
                   position-anchor: auto;
                   inset: auto 0 0;
                   width: 100%;
                   border-radius: var(--r-panel) var(--r-panel) 0 0;
                   padding-bottom: calc(1rem + env(safe-area-inset-bottom));
                   transform: translateY(100%);
                   transition-duration: 280ms;
                   transition-timing-function: var(--ease-drawer);
                 }
                 .creation:popover-open { transform: none; transition-duration: 280ms; }
                 @starting-style { .creation:popover-open { transform: translateY(100%); } }
                 .creation::backdrop { background: rgb(0 0 0 / .25); }
               }
               @media (prefers-reduced-motion: reduce) {
                 .creation, .creation:popover-open { transform: none !important; transition: opacity 120ms; }
               }
               '''
        ;style:'''
               .stack-head { flex-wrap: wrap; align-items: center; }
               .stack-head .page-copy { min-width: 0; overflow-wrap: anywhere; }
               .stack-tools, .item-actions { display: flex; gap: .5rem; align-items: center; flex-wrap: wrap; }
               .stack-menu { position: relative; }
               .stack-menu summary, .item-list summary { cursor: pointer; }
               .stack-options {
                 position: absolute;
                 inset: calc(100% + .5rem) 0 auto auto;
                 z-index: 3;
                 padding: 1rem;
                 background: var(--card);
                 border: 1px solid var(--edge);
                 border-radius: var(--r-panel);
                 width: min(32rem, 86vw);
                 max-height: 64dvh;
                 overflow: auto;
                 display: grid;
                 gap: .75rem;
               }
               .stack-options > .quiet-link { display: flex; align-items: center; min-height: 2.75rem; }
               .stack-options > .inline { justify-self: start; }
               .stack-layout { position: relative; margin-top: 1.5rem; }
               .item-list { min-width: 0; }
               .item { border-bottom: 1px solid var(--line); }
               .item-summary {
                 border-radius: var(--r-control);
                 padding: .875rem;
                 display: block;
                 list-style: none;
               }
               .item-summary::-webkit-details-marker, .stack-menu > summary::-webkit-details-marker,
               .add-card-trigger::-webkit-details-marker { display: none; }
               .item-copy { display: grid; gap: .25rem; }
               .item-title { font-weight: 650; line-height: 1.35; overflow-wrap: anywhere; }
               .item-snippet { color: var(--muted); font-size: .875rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
               .item[open] > summary { background: var(--surface-2); }
               .item[data-vim-selected] > summary { background: var(--cursor-tint); outline: 1px solid var(--cursor); outline-offset: -1px; }
               .item-detail { display: grid; gap: 1rem; min-width: 0; padding-block: 1rem; }
               .card-content, .card-form {
                 background: var(--card);
                 border: 1px solid var(--line);
                 border-radius: var(--r-panel);
                 padding: 1.25rem;
                 overflow-wrap: anywhere;
                 min-width: 0;
               }
               .card-content .prompt { font-size: 1.375rem; line-height: 1.4; padding: .5rem 0 1.5rem; }
               .card-content .answer { font-size: 1.125rem; line-height: 1.6; padding-top: 1.5rem; border-top: 1px solid var(--line); }
               .card-composer { padding-bottom: .75rem; }
               .card-form textarea { min-height: 6rem; }
               .card-form textarea, .card-form input { background: var(--surface-2); }
               .item-actions form:last-child { margin-left: auto; }
               .card-assistant { min-width: 0; }
               .card-assistant > summary { padding: .75rem 1rem; }
               .card-assistant .ai-card { margin: 0; border: 0; }
               html:not(.kb) .assist-edit { display: none; }
               @media (min-width: 1100px) {
                 .stack-layout { --master: min(22rem, 42%); height: max(24rem, 100dvh - 15rem); }
                 .item-list { width: var(--master); max-height: 100%; overflow: auto; padding-right: .5rem; }
                 .item-detail {
                   position: absolute;
                   inset: 0 0 auto calc(var(--master) + 1rem);
                   padding: 0 .25rem 1rem;
                   max-height: 100%;
                   overflow: auto;
                 }
               }
               @media (max-width: 650px) {
                 .card-composer { scroll-margin-top: calc(4.25rem + env(safe-area-inset-top)); }
                 .stack-menu { position: static; }
                 .stack-page { position: relative; }
                 .stack-options { inset: auto 0 auto 0; width: 100%; margin-top: .5rem; }
                 /* The keyboard ring scrolls a card into view: keep it
                    clear of the fixed title bar and tab bar. */
                 .item-summary {
                   padding-inline: .5rem;
                   scroll-margin-block: calc(4.25rem + env(safe-area-inset-top))
                     calc(5.05rem + env(safe-area-inset-bottom));
                 }
                 .item-actions button { padding-inline: .45rem; }
                 .card-form { padding: .875rem; }
               }
               '''
        ;style:'''
               .inbox-queue { display: grid; gap: 1rem; margin-bottom: 1.5rem; }
               .inbox-queue:empty { display: none; }
               .inbox-queue > *, .proposal-body, .diff-columns > * { min-width: 0; }
               .inbox-queue .decision-row {
                 position: sticky;
                 z-index: 1;
                 bottom: 0;
                 gap: .75rem;
                 background: var(--card);
                 padding-block: .75rem;
                 border-top: 1px solid var(--line);
               }
               .inbox-queue .decision-row .technical { display: inline-block; margin-right: .75rem; }
               .inbox-queue .decision-row .technical[open] { display: block; margin: 0 0 .5rem; }
               .inbox-queue .decision-row .technical input { width: 100%; }
               .decision-row button { overflow-wrap: anywhere; }
               .proposal-head h3, .diff-version .readable-text { font: 1.125rem/1.5 var(--font-card); }
               .proposal-head h3 { font-weight: 650; }
               .proposal-head .capture-meta { font-size: .875rem; }
               .diff-version { border-radius: var(--r-control); }
               .resolved { padding-block: 1rem; color: var(--muted); transition: opacity 150ms; }
               @starting-style { .resolved { opacity: 0; } }
               .assistant[open] #assistant-status { display: none; }
               .ai-turn { min-height: 9rem; }
               .ai-answer { min-height: 4rem; }
               .ai-send { display: flex; align-items: center; gap: .75rem; justify-content: space-between; }
               .ai-send p { font-size: .875rem; max-width: 54ch; }
               .ai-send button { flex: none; }
               .provider-head { display: flex; align-items: baseline; gap: .5rem; }
               .provider-head h2 { flex: none; font-size: 1.125rem; }
               .provider-head summary { display: grid; place-items: center; width: 2.75rem; list-style: none; }
               .provider-head details[open] { flex-basis: 100%; line-height: 1.55; }
               .provider-head:has([open]) { flex-wrap: wrap; }
               .account-list .provider { grid-template-columns: minmax(0, 1fr) auto; align-items: center; gap: 0 .75rem; }
               .account-list .provider > form { grid-column: 2; grid-row: 1 / 3; }
               .provider > details { grid-column: 1 / -1; }
               .provider > p, .account-summary { font-size: .875rem; overflow-wrap: anywhere; }
               .provider .technical > summary { width: fit-content; }
               .provider .technical form { margin-block: .75rem; }
               .settings-section > details, .settings-page > details { border-bottom: 1px solid var(--line); }
               .settings-page > details > summary { padding-inline: 0; }
               .settings-page details[open] > .disclosure-body { max-width: 42rem; }
               @container (max-width: 30rem) {
                 .ai-send { align-items: stretch; flex-direction: column; }
               }
               @media (max-width: 650px) {
                 .inbox-queue .decision-row { bottom: calc(4.45rem + env(safe-area-inset-bottom)); align-items: end; }
                 .inbox-queue .decision-row .technical { display: block; margin: 0; }
                 .inbox-queue .decision-row .technical > summary { padding-block: .6rem; }
                 .inbox-queue .capture-workflow { padding: .875rem; }
                 .capture-workflow > .proposal { padding: 0; }
                 .capture-workflow > .proposal + .proposal { padding-top: 1rem; }
                 .activity-row > summary { gap: .75rem; padding-inline: 0; }
                 .activity-state .attention { display: block; margin: 0; }
               }
               @media (prefers-reduced-motion: reduce) { .resolved { transition-duration: 120ms; } }
               '''
      ==
      ;body
        =hx-boost   "true"
        =hx-target  "#seer-app"
        =hx-select  "#seer-app"
        =hx-swap    "outerHTML show:top"
        ;main#seer-app.app-shell
          =hx-indicator            "#request-status"
          =hx-on-htmx-before-swap  stale-shell-reload
          ;a.skip.button(href "#content", hx-boost "false"): Skip to content
          ;aside.sidebar
            ;a.brand(href "/apps/seer/review")
              ;span: Seer
            ==
            ;nav.primary-nav(aria-label "Primary")
              ;a
                =class         ?:(review-active "nav-link active" "nav-link")
                =aria-current  ?:(review-active "page" "false")
                =href          "/apps/seer/review"
                ;span.nav-label
                  ;span: Review
                  ;kbd.nav-key(aria-hidden "true"): g r
                ==
                ;span#review-count.nav-count: {(scow %ud (lent reviews))}
              ==
              ;a
                =class         ?:(inbox-active "nav-link active" "nav-link")
                =aria-current  ?:(inbox-active "page" "false")
                =href          "/apps/seer/inbox"
                ;span.nav-label
                  ;span: Inbox
                  ;kbd.nav-key(aria-hidden "true"): g i
                ==
                ;span#inbox-count.nav-count: {(scow %ud inbox-count)}
              ==
              ;a
                =class         ?:(library-active "nav-link active" "nav-link")
                =aria-current  ?:(library-active "page" "false")
                =href          "/apps/seer/stacks"
                ;span.nav-label
                  ;span: Library
                  ;kbd.nav-key(aria-hidden "true"): g l
                ==
                ;span.nav-count: {(scow %ud stack-count)}
              ==
              ;a
                =class         ?:(shared-active "nav-link active" "nav-link")
                =aria-current  ?:(shared-active "page" "false")
                =href          "/apps/seer/subscriptions"
                ;span.nav-label
                  ;span: Shared
                  ;kbd.nav-key(aria-hidden "true"): g s
                ==
                ;span.nav-count: {(scow %ud subscription-count)}
              ==
            ==
            ;button.app-menu-button.secondary(type "button", popovertarget "app-menu"): More
            ;nav#app-menu.utility-nav(aria-label "App", popover "auto")
              ;a
                =href          "/apps/seer/activity"
                =aria-current  ?:(activity-active "page" "false")
                Activity
              ==
              ;a
                =href          "/apps/seer/settings"
                =aria-current  ?:(settings-active "page" "false")
                Settings
              ==
              ;button.key-hint-button(type "button", data-key-help-open "", aria-label "Keyboard shortcuts")
                ;kbd.key: ?
              ==
            ==
            ;div.sidebar-foot: {(scow %p our)}
          ==
          ;div.workspace
            ;+  [[%div status-attrs] ~]
            ;div#content.content(tabindex "-1")
              ;+
              ?^  resolution  ;div#request-notice(role "alert");
              ?~  notice
                ;div#request-notice(role "alert");
              ;div#request-notice.flash(role "status")
                ;p: {(trip u.notice)}
                ;+  ?:  activity-active  ;span.hidden;
                    ;a.quiet-link(href "/apps/seer/activity"): View activity
              ==
              ;+  page-body
            ==
          ==
          ;+  key-help
        ==
      ==
    ==
  ::
  ++  page-body
    ^-  manx
    ?-  -.page
      %review         review-page
      %inbox          inbox-page
      %stacks         stacks-page
      %subscriptions  subscriptions-page
      %activity       activity-page
      %settings       settings-page
      %stack          (stack-page owner.page name.page)
      %stack-browse   (stack-page owner.page name.page)
    ==
  ::
  ++  inbox-captures
    ::  Walk the map without materializing completed history. Only active
    ::  captures and the twenty most recent completed rows are retained.
    ::
    =/  tree=(map @tas capture)  captures
    =/  active=(list [@tas capture])  ~
    =/  recent=(list [@tas capture])  ~
    =/  completed=@ud  0
    |-
    ^-  [active=(list [@tas capture]) recent=(list [@tas capture]) completed=@ud]
    ?~  tree  [active recent completed]
    =/  right  $(tree r.tree)
    =.  active  active.right
    =.  recent  recent.right
    =.  completed  completed.right
    ?:  =(%open status.q.n.tree)
      $(tree l.tree, active [n.tree active])
    $(tree l.tree, recent (retain-recent-capture n.tree recent 20), completed +(completed))
  ::
  ++  retain-recent-capture
    |=  [row=[@tas capture] rows=(list [@tas capture]) limit=@ud]
    ^-  (list [@tas capture])
    ?:  =(0 limit)  ~
    ?~  rows  ~[row]
    ::  Captures have no updated-at: use created-at, then alphabetical ID.
    ::
    =/  before=?
      ?:  =(created-at.+.row created-at.+.i.rows)
        (aor -.row -.i.rows)
      (gth created-at.+.row created-at.+.i.rows)
    ::  ?~ narrowed rows to nonempty; scag's ^+ b result may still be empty.
    ?:  before  [row (scag (dec limit) ^-((list [@tas capture]) rows))]
    [i.rows $(rows t.rows, limit (dec limit))]
  ::
  ++  inbox-page
    ^-  manx
    =/  selected  inbox-captures
    =/  requests
      %+  sort  ~(tap by changes)
      |=  [a=[@tas change-request] b=[@tas change-request]]
      (gth updated-at.+.a updated-at.+.b)
    =/  grouped
      %+  skid  requests
      |=  [id=@tas request=change-request]
      ?=(?(%applied %rejected) status.request)
    =/  finished  p.grouped
    =.  requests  q.grouped
    =/  batches
      %+  skid  active.selected
      |=  [id=@tas session=capture]
      ?=(^ proposals.session)
    =/  plans
      %+  skid  requests
      |=  [id=@tas request=change-request]
      =(%ready status.request)
    ;section.inbox-page
      ;header.page-head
        ;div.page-copy
          ;h1: Inbox
        ==
      ==
      ;+  ?.  ?&(?=(~ resolution) ?=(~ active.selected) ?=(~ requests))  ;span.hidden;
          ;div.empty-state.inbox-empty
            ;h2: Nothing waiting for review
            ;a.quiet-link(href "/apps/seer/stacks"): Go to your library
          ==
      ;div.inbox-queue
        ;+  ?~  resolution  ;span.hidden;
            ;p.resolved(role "status"): {u.resolution}
        ;*  (turn p.batches capture-section)
        ;*  (turn p.plans change-row)
        ;*  (turn q.plans change-row)
        ;*  (turn q.batches capture-section)
      ==
      ;div.inbox-compose
        ;details.composer
          ;summary
            ;strong: Draft new cards
          ==
          ;div.disclosure-body
            ;form
              =method   "post"
              =action   "/apps/seer/actions/begin-capture"
              =hx-post  "/apps/seer/actions/begin-capture"
              ;label
                ;span: Topic
                ;input(name "title", required "", maxlength "1024", placeholder "How photosynthesis works");
              ==
              ;label
                ;span: What do you want to learn?
                ;textarea(name "goal", required "", maxlength "131072", placeholder "Explain how plants turn sunlight into energy.");
              ==
              ;label
                ;span: From (optional)
                ;input(name "source", maxlength "1024", placeholder "Biology notes, chapter 3");
              ==
              ;p.muted: You can attach the source text after creating the draft.
              ;button(type "submit"): Create card draft
            ==
          ==
        ==
        ;details.composer
          ;summary
            ;strong: Request a change
          ==
          ;div#change-request.disclosure-body
            ;+  ?^  available-models  ;span.hidden;
                ;p.muted
                  ;a(href "/apps/seer/settings"): Connect an assistant
                  ;+  ;/(" to request a change.")
                ==
            ;+  ?~  available-models  ;span.hidden;
                ;form.command-form
                  =method   "post"
                  =action   "/apps/seer/actions/request-change"
                  =hx-post  "/apps/seer/actions/request-change"
                  ;input(type "hidden", name "start", value "false");
                  ;label
                    ;span: What should change?
                    ;textarea(name "prompt", required "", placeholder "Shorten the answers in my Biology stack.");
                  ==
                  ;div.two
                    ;label
                      ;span: Change
                      ;select(name "target")
                        ;option(value "library"): My library
                        ;option(value "desk"): An improvement to Seer (written proposal)
                      ==
                    ==
                    ;label
                      ;span: Assistant
                      ;+  assistant-picker
                    ==
                  ==
                  ;button(type "submit"): Create change request
                ==
          ==
        ==
      ==
      ;+  ?.  ?|(?=(^ recent.selected) ?=(^ finished))  ;span.hidden;
          ;details.reveal.completed-history
            ;summary: Completed drafts and changes
            ;div.disclosure-body
              ;p.muted: Showing the latest 20 completed drafts.
              ;div.stack-list
                ;*  %+  turn  recent.selected
                    |=  [capture-id=@tas session=capture]
                    (capture-history-row capture-id session)
              ==
              ;*  %+  turn  finished
                  |=  [change-id=@tas request=change-request]
                  (change-row change-id request)
            ==
          ==
    ==
  ::
  ++  change-row
    |=  [change-id=@tas request=change-request]
    ^-  manx
    =/  active=?
      ?|  =(%pending status.request)
          =(%working status.request)
      ==
    =/  description=tape
      ?:  =(0 id.profile.request)  "Suggested by an assistant"
      (trip label.profile.request)
    =/  status=tape
      ?-  status.request
        %draft     "Draft"
        %pending   "Queued"
        %working   "Preparing changes"
        %ready     "Ready to review"
        %failed    "Needs attention"
        %applied   "Applied"
        %rejected  "Closed"
      ==
    =/  change-tape=tape  (tas-tape change-id)
    %-  poll-region
    :-  "change-{(scow %ux (sham change-id))}"
    :-  "/apps/seer/inbox"
    :-  active
    ;article.capture.change-request
      =data-key-item  "change|{change-tape}"
      =tabindex       "-1"
      ;div.capture-head
        ;div.capture-copy
          ;h3: {(trip prompt.request)}
          ;div.capture-meta
            ;span: {description}
            ;+  (source-count packet.request)
          ==
        ==
        ;+  ?:  ?|(active =(%ready status.request))  ;span.hidden;
            ;span.meta: {status}
      ==
      ;div.proposal-body.change-body
        ;+  (work-panel [%change our %root change-id] 'inbox')
        ;+
        ?-  status.request
          %draft
            ;div
              ;p.muted: You will review the result before it changes your library.
              ;+  ?:  =(%toil provider.profile.request)  ;span.hidden;
                  (work-context-panel [%change change-id])
              ;p.muted: Your AI provider may charge for this request.
              ;form.inline
                =data-key-actions  ""
                =method   "post"
                =action   "/apps/seer/actions/start-change"
                =hx-post  "/apps/seer/actions/start-change"
                ;input(type "hidden", name "change-id", value change-tape);
                ;button(type "submit"): Prepare changes
              ==
              ;form.inline
                =data-key-actions  ""
                =method   "post"
                =action   "/apps/seer/actions/reject-change"
                =hx-post  "/apps/seer/actions/reject-change"
                ;input(type "hidden", name "change-id", value change-tape);
                ;button.secondary(type "submit"): Discard draft
              ==
            ==
          %pending
            %-  thinking-indicator
            "Waiting for the assistant…"
          %working
            %-  thinking-indicator
            "Preparing changes…"
          %ready
            (change-ready change-id request)
          %failed
            ;div
              ;details.technical
                ;summary: Error details
                ;p.readable-text: {(trip response.request)}
              ==
              ;p.muted: Check the request activity before trying again. A second request may incur another charge.
              ;+  ?:  =(%toil provider.profile.request)  ;span.hidden;
                  (work-context-panel [%change change-id])
              ;div.decision-row(data-key-actions "")
                ;form.inline
                  =method   "post"
                  =action   "/apps/seer/actions/retry-change"
                  =hx-post  "/apps/seer/actions/retry-change"
                  ;input(type "hidden", name "change-id", value change-tape);
                  ;button.secondary(type "submit"): Try again
                ==
                ;form.inline
                  =method   "post"
                  =action   "/apps/seer/actions/reject-change"
                  =hx-post  "/apps/seer/actions/reject-change"
                  ;input(type "hidden", name "change-id", value change-tape);
                  ;button.secondary(type "submit"): Reject
                ==
              ==
            ==
          %applied
            (change-result change-id request "Changes applied.")
          %rejected
            (change-result change-id request "No proposed changes were applied.")
        ==
        ;+  (packet-panel packet.request citations.request)
        ;+  ?:  =(0 id.profile.request)  ;span.hidden;
            (learning-panel [%change change-id] prompt.request provider.profile.request)
      ==
    ==
  ::
  ++  change-ready
    |=  [change-id=@tas request=change-request]
    ^-  manx
    =/  preview
      %:  validate-plan:effects
        our  updated-at.request  stacks  versions.control
        operations.request  preconditions.request
      ==
    =/  projection  (preview-json:effects preview 262.144)
    ;div
      ;div.proposal-answer: {(trip summary.request)}
      ;+
      ?:  =(%desk target.request)
        ;div.provenance
          ;p: A written proposal for a developer to implement.
          ;details.reveal
            ;summary: Read the proposal
            ;div.proposal-answer: {(trip artifact.request)}
          ==
        ==
      (effect-panel preview projection ~)
      ;+  ?.  ?&  =(%library target.request)
                  !=(plan.request `digest.preview)
              ==
            ;span.hidden;
          ;p.proposal-conflict: This preview no longer matches the proposed change. Reject it and request an updated plan.
      ;div.decision-row(data-key-actions "")
        ;form.inline
          =method   "post"
          =action   "/apps/seer/actions/reject-change"
          =hx-post  "/apps/seer/actions/reject-change"
          ;input(type "hidden", name "change-id", value (tas-tape change-id));
          ;button.secondary(type "submit"): Reject
        ==
        ;+
        ?.  ?&  =(%library target.request)
                =(%ok status.preview)
                =(plan.request `digest.preview)
                (projection-complete projection)
            ==
          ;span.muted: Approval unavailable
        ;form.inline
          =method   "post"
          =action   "/apps/seer/actions/apply-change"
          =hx-post  "/apps/seer/actions/apply-change"
          ;input(type "hidden", name "change-id", value (tas-tape change-id));
          ;input(type "hidden", name "digest", value (scow %ux digest.preview));
          ;button(type "submit"): Apply
        ==
      ==
    ==
  ::
  ++  change-result
    |=  [change-id=@tas request=change-request label=tape]
    ^-  manx
    ;div
      ;p.muted: {label}
      ;+  ?:  =('' summary.request)  ;span.hidden;
          ;div.proposal-answer: {(trip summary.request)}
      ;div.decision-row(data-key-actions "")
        ;form.inline
          =method   "post"
          =action   "/apps/seer/actions/delete-change"
          =hx-post  "/apps/seer/actions/delete-change"
          ;input(type "hidden", name "change-id", value (tas-tape change-id));
          ;button.danger(type "submit"): Remove from history
        ==
      ==
    ==
  ::
  ++  capture-section
    |=  [capture-id=@tas session=capture]
    ^-  manx
    =/  drafts=(list [@tas proposal])  ~(tap by proposals.session)
    =/  attrs=mart
      :*  [%class "capture"]
          ?^(drafts ~ ~[[%data-key-item "capture|{(tas-tape capture-id)}"] [%tabindex "-1"]])
      ==
    :-  [%article attrs]
    :~
      ?^  drafts  ;span.hidden;
      ;div.capture-head
        ;h3: {(trip title.session)}
      ==
      ;div.capture-workflow
        ;+  ?^  drafts  ;span.hidden;
            ;div.disclosure-body
              ;p.muted: Prepare sources, then ask your assistant to suggest cards.
              ;+  (work-context-panel [%capture capture-id])
              ;+  (capture-packet-form capture-id ?=(^ packet.session))
              ;+  ?~  packet.session  ;span.hidden;
                  =/  frozen  (~(get by packets.evidence) u.packet.session)
                  ?~  frozen  ;span.hidden;
                  ?^  (packet-egress-error:ev u.frozen contexts evidence)
                    ;p.proposal-conflict: Resolve the issue in Prepared sources, then prepare them again.
                  ;div.disclosure-body
                    ;p.muted: Check the prepared sources below, then send this message to your assistant:
                    ;label
                      ;span: Message for your assistant
                      ;textarea(readonly "", rows "3"): Review the prepared sources for draft "{(trip title.session)}" (ID: {(tas-tape capture-id)}), then suggest cards and send them to Seer for me to review.
                    ==
                  ==
              ;+  (packet-panel packet.session ~)
            ==
        ;*  %+  turn  drafts
            |=  [proposal-id=@tas draft=proposal]
            (proposal-row capture-id proposal-id draft)
        ;details.technical
          ;summary: Draft details
          ;div.disclosure-body
            ;p: {(trip title.session)} · {(trip goal.session)}
            ;+  ?:  =(0 approved.session)  ;span.hidden;
                ;p: {(scow %ud approved.session)} added to library
            ;p
              ;+  ;/("Created ")
              ;+  (local-time created-at.session)
            ==
            ;p: From: {(trip source.session)}
            ;p: Created by: {(trip created-by.session)}
            ;p: Draft ID: {(tas-tape capture-id)}
            ;+  (scope-learning-panel [%capture capture-id])
            ;form.inline(hx-confirm "Discard this draft and its remaining card suggestions? Approved cards stay in your library.", data-key-actions "")
              =method   "post"
              =action   "/apps/seer/actions/discard-capture"
              =hx-post  "/apps/seer/actions/discard-capture"
              ;input(type "hidden", name "capture", value (tas-tape capture-id));
              ;button.danger(type "submit"): Discard draft
            ==
          ==
        ==
      ==
    ==
  ::
  ++  source-count
    |=  ref=(unit @ux)
    ^-  manx
    =/  count=@ud
      ?~  ref  0
      =/  packet  (~(get by packets.evidence) u.ref)
      ?~  packet  0
      (lent entries.u.packet)
    ;span: {(scow %ud count)} {?:(=(count 1) "source" "sources")}
  ::
  ++  proposal-row
    |=  [capture-id=@tas proposal-id=@tas draft=proposal]
    ^-  manx
    =/  preview
      (proposal-preview:effects our created-at.draft stacks versions.control draft)
    =/  projection  (preview-json:effects preview 262.144)
    =/  conflict=?
      ?|(!=(%ok status.preview) !(projection-complete projection))
    =/  proposal-tape=tape  (tas-tape proposal-id)
    =/  destination=tape
      =/  parent  (~(get by stacks) stack.draft)
      ?~  parent  (tas-tape stack.draft)
      (stack-title u.parent)
    ;article.proposal(data-key-item "proposal|{(tas-tape capture-id)}|{proposal-tape}", tabindex "-1")
      ;div.proposal-head
        ;div.capture-copy
          ;h3: {(trip title.draft)}
        ==
        ;div.capture-meta
          ;span: Suggested by {(trip created-by.draft)}
          ;+  (source-count packet.draft)
        ==
      ==
      ;div.proposal-body
        ;+  (effect-panel preview projection `title.draft)
        ;details.reveal
          ;summary: Why this card?
          ;div.disclosure-body
            ;p: {(trip objective.draft)}
            ;p: {(trip rationale.draft)}
            ;p: {(trip why-new.draft)}
            ;+  ?:  =('' caveat.draft)  ;span.hidden;
                ;p.muted: {(trip caveat.draft)}
            ;details.technical
              ;summary: Suggestion details
              ;p: Source note: {(trip source.draft)}
              ;p: Claim: {(trip claim.draft)}
            ==
          ==
        ==
        ;+  (packet-panel packet.draft citations.draft)
        ;+  ?~  packet.draft  ;div.hidden;
            =/  packet  (~(get by packets.evidence) u.packet.draft)
            ?~  packet  ;div.hidden;
            (learning-panel [%capture capture-id] objective.draft provider.profile.request.u.packet)
        ;div.decision-row(data-key-actions "")
          ;form.inline
            =method   "post"
            =action   "/apps/seer/actions/reject-proposal"
            =hx-post  "/apps/seer/actions/reject-proposal"
            ;input(type "hidden", name "capture", value (tas-tape capture-id));
            ;input(type "hidden", name "proposal", value proposal-tape);
            ;details.technical
              ;summary: Reason (optional)
              ;input(name "reason", aria-label "Reason for rejection", maxlength "1024");
            ==
            ;button.secondary(type "submit"): Reject
          ==
          ;+
          ?:  conflict
            ;span.hidden;
          ;form.inline
            =method   "post"
            =action   "/apps/seer/actions/approve-proposal"
            =hx-post  "/apps/seer/actions/approve-proposal"
            ;input(type "hidden", name "capture", value (tas-tape capture-id));
            ;input(type "hidden", name "proposal", value proposal-tape);
            ;input(type "hidden", name "digest", value (scow %ux digest.preview));
            ;button(type "submit"): Add to {destination}
          ==
        ==
      ==
    ==
  ::
  ++  capture-history-row
    |=  [capture-id=@tas session=capture]
    ^-  manx
    ;article.stack-row(data-key-item "capture-history|{(tas-tape capture-id)}", tabindex "-1")
      ;div.stack-link
        ;div.stack-name
          ;h3: {(trip title.session)}
          ;div.meta
            ;+  (local-time created-at.session)
          ==
        ==
        ;div.row-end
          ;span: {(scow %ud approved.session)} approved · {(scow %ud rejected.session)} rejected
          ;form.inline(hx-confirm "Remove this completed draft from history? Approved cards stay in your library.", data-key-actions "")
            =method   "post"
            =action   "/apps/seer/actions/delete-capture"
            =hx-post  "/apps/seer/actions/delete-capture"
            ;input(type "hidden", name "capture", value (tas-tape capture-id));
            ;button.danger(type "submit"): Remove
          ==
        ==
      ==
    ==
  ::
  ++  review-page
    ^-  manx
    =/  total  (lent reviews)
    ?~  reviews
      review-empty
    ;section#session.review-session
      =data-review     ""
      =data-remaining  (a-co:co total)
      ;*  rwkv-loader
      ;header.session-bar
        ;h1.session-title: Review
        ;span.session-tally: · {(scow %ud total)} left
      ==
      ;div.session-progress(data-progress "", aria-hidden "true")
        ;div.session-progress-fill(data-progress-fill "");
      ==
      ;+  (review-card i.reviews (need head-revision))
    ==
  ::
  ::  +rwkv-loader: the browser rwkv engine, only when an artifact is set
  ::
  ++  rwkv-loader
    ^-  marl
    ?.  loader  ~
    :~  ;script(src "/apps/seer/rwkv-loader.js");
    ==
  ::
  ++  next-due
    ^-  (unit @da)
    ?:  loader  ~
    %-  ~(rep by stacks)
    |=  [[@tas parent=stack] earliest=(unit @da)]
    ^-  (unit @da)
    =/  candidate=(unit @da)
      %-  ~(rep by items.parent)
      |=  [[@tas row=item] best=(unit @da)]
      ^-  (unit @da)
      ?~  last-review.row  best
      =/  due=@da  (add u.last-review.row interval.learn.row)
      ?:  ?&(?=(^ best) (lte u.best due))  best
      `due
    ?~  candidate  earliest
    ?~  earliest  candidate
    ?:  (lth u.candidate u.earliest)  candidate
    earliest
  ::
  ++  review-empty
    ^-  manx
    ;section#session.review-session
      =data-review     ""
      =data-remaining  "0"
      =hx-get          "/apps/seer/review"
      =hx-trigger      "every 5s"
      =hx-target       "this"
      =hx-select       "#session"
      =hx-select-oob   "#review-count"
      =hx-disinherit   "hx-select-oob"
      =hx-swap         "outerHTML"
      =hx-push-url     "false"
      =hx-indicator    "this"
      ;*  rwkv-loader
      ;header.session-bar
        ;h1.session-title: Review
      ==
      ;div.session-progress(data-progress "", hidden "", aria-hidden "true")
        ;div.session-progress-fill(data-progress-fill "");
      ==
      ;div.review-done(hx-target "#seer-app", hx-select "#seer-app", hx-push-url "true", hx-swap "outerHTML show:top", hx-indicator "#request-status")
        ;div.done-block(data-fresh "")
          ;h2.done-title: All caught up.
          ;+  =/  due  next-due
              ?~  due  ;span.hidden;
              ;p.done-copy
                ;+  ;/("Next review: ")
                ;+  (local-time u.due)
              ==
          ;a.button.secondary(href "/apps/seer/stacks"): Open library
        ==
        ;div.done-block(data-complete "", hidden "")
          ;h2.done-title: Session complete
          ;p.done-copy(data-complete-line "");
          ;a.button.secondary(href "/apps/seer/stacks"): Open library
        ==
      ==
    ==
  ::
  ++  review-card
    |=  [rev=review revision=@t]
    ^-  manx
    =/  maybe-stack  (lookup-stack who.rev stack.rev)
    ?~  maybe-stack
      ;div.empty: This review points to a stack that is no longer available.
    =/  maybe-item  (~(get by items.u.maybe-stack) item.rev)
    ?~  maybe-item
      ;div.empty: This review points to a card that is no longer available.
    ::  the ship refuses a grade that would change another card
    ::  (+misaddressed-grade), so the page offers none
    ::
    =/  misaddressed  (misaddressed-grade:seer our rev maybe-stack)
    ?:  =(`%review-card-misfiled misaddressed)
      ;div.empty: This card is stored under the name of another card, so it can't be graded.
    ?^  misaddressed
      ;div.empty: Grading this card would take another card of the same name out of the review queue, so it can't be graded.
    =/  current  u.maybe-item
    =/  card-key=tape
      ;:  weld
        "{(scow %p who.rev)}|"
        "{(tas-tape stack.rev)}|"
        "{(tas-tape item.rev)}"
      ==
    =/  origin=tape
      ?:  =(who.rev our)
        (stack-title u.maybe-stack)
      "{(stack-title u.maybe-stack)} · {(scow %p who.rev)}"
    =/  views  (parse:cloze (clean-body:effects front.content.current))
    ?:  found.views
      ::  a card's ID is usually made from its title, which can give the
      ::  answer away
      =/  opaque  (scow %uv (sham card-key))
      (cloze-card rev revision current opaque origin [prompt filled]:views)
    ;div
      ;article.review-card
        =data-review-card  ""
        =tabindex          "-1"
        =data-key-item     "review|{(scow %p who.rev)}|{(tas-tape stack.rev)}|{(tas-tape item.rev)}"
        =aria-label        (trip title.content.current)
        ;header.review-top
          ;div.review-origin
            ;strong.review-title(dir "auto"): {(trip title.content.current)}
            ;span.review-stack: {origin}
          ==
        ==
        ;div.review-prompt(dir "auto"): {(trip (clean-body:effects front.content.current))}
        ;details.flip
          =data-persist  "reveal|{card-key}|{(trip revision)}"
          ;summary.flip-bar
            ;span.flip-show: Show answer
            ;span.flip-hide: Hide answer
            ;kbd.key-hint: space
          ==
          ;div.review-answer(dir "auto"): {(trip (clean-body:effects back.content.current))}
          ;div.grade-row
            ;+  (grade-form rev revision box.learn.current %again "Again" "1")
            ;+  (grade-form rev revision box.learn.current %hard "Hard" "2")
            ;+  (grade-form rev revision box.learn.current %good "Good" "3")
            ;+  (grade-form rev revision box.learn.current %easy "Easy" "4")
          ==
        ==
      ==
      ;+  (review-assistant rev "/apps/seer/review" 'review')
    ==
  ::
  ::  A card whose front holds cloze deletions. Until the learner asks for
  ::  this exact revision, the page holds none of the answer, back, title, ID
  ::  or assistant history: hiding them on the page would still send them.
  ++  cloze-card
    |=  $:  rev=review
            revision=@t
            =item
            card-key=tape
            origin=tape
            prompt=tape
            filled=tape
        ==
    ^-  manx
    =/  shown=?  ?&(?=(%review -.page) =(`revision reveal.page))
    =/  url=tape  "/apps/seer/review/reveal?head={(trip revision)}"
    =/  title=tape  ?:(shown (trip title.content.item) "Cloze")
    =/  attrs=mart
      :*  [%class "flip cloze"]
          [%data-persist "reveal|{card-key}|{(trip revision)}"]
          ::  Back must ask the ship again, not restore a revealed answer
          [%hx-history "false"]
          ?:(shown [[%data-shown ""] ~] ~)
      ==
    ;div
      ;article.review-card
        =data-review-card  ""
        =tabindex          "-1"
        =data-key-item     "review|{card-key}"
        =aria-label        title
        ;header.review-top
          ;div.review-origin
            ;strong.review-title(dir "auto"): {title}
            ;span.review-stack: {origin}
          ==
        ==
        ;div.review-prompt(dir "auto"): {?:(shown filled prompt)}
        ;+
        :-  [%div attrs]
        ?.  shown
          :~  ;a.flip-bar(href url, hx-push-url "false")
                ;span: Show answer
                ;kbd.key-hint: space
              ==
          ==
        :~  ;a.flip-bar(href "/apps/seer/review", hx-push-url "false"): Hide answer
            ;div.review-answer(dir "auto"): {(trip (clean-body:effects back.content.item))}
            ;div.grade-row
              ;+  (grade-form rev revision box.learn.item %again "Again" "1")
              ;+  (grade-form rev revision box.learn.item %hard "Hard" "2")
              ;+  (grade-form rev revision box.learn.item %good "Good" "3")
              ;+  (grade-form rev revision box.learn.item %easy "Easy" "4")
            ==
        ==
      ==
      ;*  ?.  shown  ~
          [(review-assistant rev url (cat 3 'review/' revision)) ~]
    ==
  ::
  ::  .url and .return bring the learner back to the page the panel is on
  ++  review-assistant
    |=  [rev=review url=tape return=@t]
    ^-  manx
    =/  rows=(list [@tas card-question])
      (card-questions who.rev stack.rev item.rev)
    ?:  ?&(?=(~ available-models) ?=(~ rows))
      ;a.assistant-bar(href "/apps/seer/settings"): Ask about this card · Settings
    =/  waiting=?  (questions-waiting rows)
    =/  card-key=tape
      ;:  weld
        "{(scow %p who.rev)}|"
        "{(tas-tape stack.rev)}|"
        "{(tas-tape item.rev)}"
      ==
    =/  attrs=mart
      :*  [%class "assistant"]
          [%data-persist "assist|{card-key}"]
          ?:(?=(^ rows) [[%open ""] ~] ~)
      ==
    :-  [%details attrs]
    :~
      ;summary.assistant-bar
        ;span.assistant-label: Ask about this card
        ;span#assistant-status
          ;+  ?:  waiting
                ;span.meta: Waiting
              ?:  ?=(^ rows)
                ;span.pill: {(scow %ud (lent rows))} asked
              ;kbd.key-hint: i
        ==
      ==
      ;div.assistant-body
        ;+
        %:  question-panel
          who.rev
          stack.rev
          item.rev
          rows
          url
          return
        ==
      ==
    ==
  ::
  ++  key-row
    |=  [keys=(list tape) text=tape]
    ^-  manx
    ;div.key-row
      ;dt
        ;*  %+  turn  keys
            |=  key=tape
            ;kbd.key: {key}
      ==
      ;dd: {text}
    ==
  ::
  ::  Every page gets the shared keys; the page section lists only what
  ::  that page supports. No key applies, rejects or deletes: those need
  ::  Enter or Space on the focused button.
  ++  key-help
    ^-  manx
    =/  page-rows=(list manx)
      ?-  -.page
          %review
        :~  (key-row ~["space"] "Show the answer, then grade Good")
            (key-row ~["1" "2" "3" "4"] "Again · Hard · Good · Easy")
        ==
          %inbox
        :~  (key-row ~["enter"] "Focus decisions")
            (key-row ~["o"] "Preview the selected proposal or change")
            (key-row ~["i"] "Reason field of the selected item")
        ==
          %settings
        :~  (key-row ~["enter"] "Focus the selected account's actions: Sign in, Sign out, Cancel, or the code field")
        ==
          %activity
        :~  (key-row ~["o"] "Expand the selected action")
            (key-row ~["enter"] "Focus the selected action's links, or the search form")
        ==
          ?(%stacks %subscriptions)
        :~  (key-row ~["enter"] "Open the selected stack")
        ==
          ?(%stack %stack-browse)
        :~  (key-row ~["o" "l" "h"] "Toggle · open · close the selected card")
            (key-row ~["i"] "Ask the assistant about the selected card")
        ==
      ==
    ;dialog.key-help
      =data-key-help  ""
      =aria-label     "Keyboard shortcuts"
      ;h2.key-title: Keyboard
      ;dl.key-list
        ;*  page-rows
        ;+  (key-row ~["j" "k"] "Next · previous item")
        ;+  (key-row ~["l" "h" "o"] "Open · close · toggle the focused disclosure")
        ;+  (key-row ~["J" "K" "d" "u"] "Scroll line · half page")
        ;+  (key-row ~["g g" "g b" "G"] "Jump to top · bottom")
        ;+  (key-row ~["g r" "g i" "g l" "g s"] "Review · Inbox · Library · Shared")
        ;+  (key-row ~["z a" "z o" "z c" "z R" "z M"] "Toggle · open · close · expand all · collapse all")
        ;+  (key-row ~["i" "g a"] "Enter the focused form · open the Assistant")
        ;+  (key-row ~["esc"] "Back to the selected item · leave a field · hide the answer")
        ;+  (key-row ~["?"] "Open · close this help")
      ==
      ;form.key-close(method "dialog")
        ;button.secondary(type "submit"): Close
      ==
    ==
  ::
  ++  login-panel
    |=  return=@t
    ^-  manx
    =/  codex-request=(unit login-request)  (~(get by logins) %login-codex)
    =/  claude-request=(unit login-request)  (~(get by logins) %login-claude)
    ;section#login-panel.settings-section.login-panel
      ;div.provider-head
        ;h2: Assistant accounts
        ;details.technical(data-persist "login|how")
          ;summary(aria-label "How sign-in works"): ?
          ;p: This ship signs in and renews your credentials. It stores them outside your library. Signing out removes them from this ship only.
        ==
      ==
      ;div.account-list
        ;+  %:  poll-region
              "provider-codex"  "/apps/seer/settings"  (login-request-polling codex-request)
              (login-provider %codex "Codex" codex-request return)
            ==
        ;+  %:  poll-region
              "provider-claude"  "/apps/seer/settings"  (login-request-polling claude-request)
              (login-provider %claude "Claude Code" claude-request return)
            ==
      ==
    ==
  ::
  ++  login-provider
    |=  $:  provider=ai-provider
            label=tape
            request=(unit login-request)
            return=@t
        ==
    ^-  manx
    =/  account=(unit account-view)  (~(get by accounts) provider)
    ?~  request  (login-idle-card provider label account return)
    =/  req=login-request  u.request
    ?-  status.req
        %pending
      (login-status-card label req return "Starting sign-in on this ship…")
        %working
      %:  login-status-card
        label
        req
        return
        ?:  ?&(=('' user-code.req) =('' auth-url.req))
          "Contacting the provider…"
        "Completing sign-in…"
      ==
        %challenge
      (login-challenge-card label req return)
        %done
      ?~  account  (login-idle-card provider label ~ return)
      (login-done-card provider label u.account req return)
        %failed
      (login-failed-card label req return)
    ==
  ::
  ::  poll the panel while the ship is still running a sign-in.
  ++  login-request-polling
    |=  request=(unit login-request)
    ^-  ?
    ?~  request  %.n
    ?=(?(%pending %working %challenge) status.u.request)
  ::
  ++  account-method-label
    |=  [provider=ai-provider method=account-method]
    ^-  tape
    ?-  method
      %oauth        ?:(=(%codex provider) "ChatGPT/Codex sign-in" "Claude sign-in")
      %setup-token  "Setup token"
      %api-key      "API key"
    ==
  ::
  ::  what the ship holds for a provider, never the tokens themselves.
  ++  account-summary
    |=  [provider=ai-provider account=(unit account-view)]
    ^-  manx
    ?~  account
      ;p.muted: Not signed in
    =/  acct=account-view  u.account
    =/  renewal-copy=tape
      ?:  =('' renewal-error.acct)  ""
      (trip (problem-description:seer `@tas`renewal-error.acct))
    ;div.account-summary
      ;p.muted: Signed in · {(account-method-label provider method.acct)}
      ;+  ?:  =('' account.acct)  ;span.hidden;
          ;p: {(trip account.acct)}
      ;+  ?~  expires.acct  ;span.hidden;
          ;p.muted
            ;+  ;/("Expires ")
            ;+  (local-time u.expires.acct)
          ==
      ;+  ?.  renewing.acct  ;span.hidden;
          ;p.muted: Renewing…
      ;+  ?:  =("" renewal-copy)  ;span.hidden;
          ;p.proposal-conflict: {renewal-copy}
      ;+  ?.  renewal-terminal.acct  ;span.hidden;
          ;p.proposal-conflict: This ship can no longer renew the sign-in. Sign in again.
    ==
  ::
  ++  login-idle-card
    |=  [provider=ai-provider label=tape account=(unit account-view) return=@t]
    ^-  manx
    ;article.panel.provider(data-key-item "login|{(trip provider)}", tabindex "-1")
      ;h3: {label}
      ;+  (account-summary provider account)
      ;+  ?~  account
            (login-start-form provider %.n return)
          (refresh-catalog-form provider)
      ;+  ?~  account  ;span.hidden;
          ;details.technical
            ;summary: Manage sign-in
            ;div.disclosure-body
              ;+  (login-start-form provider %.y return)
              ;+  (logout-form provider)
            ==
          ==
      ;+  (import-account-details provider label)
    ==
  ::
  ++  login-start-form
    |=  [provider=ai-provider again=? return=@t]
    ^-  manx
    =/  text=tape  ?:(again "Sign in again" "Sign in")
    ;form
      =data-key-actions  ""
      =method   "post"
      =action   "/apps/seer/actions/request-login"
      =hx-post  "/apps/seer/actions/request-login"
      =hx-swap  "outerHTML"
      ;input(type "hidden", name "provider", value (trip provider));
      ;input(type "hidden", name "return", value (trip return));
      ;button(type "submit", aria-label "{text} · {(trip provider)}"): {text}
    ==
  ::
  ++  logout-form
    |=  provider=ai-provider
    ^-  manx
    ;form
      =data-key-actions  ""
      =method   "post"
      =action   "/apps/seer/actions/request-logout"
      =hx-post  "/apps/seer/actions/request-logout"
      =hx-swap  "outerHTML"
      ;input(type "hidden", name "provider", value (trip provider));
      ;input(type "hidden", name "return", value "settings");
      ;button.secondary(type "submit"): Sign out on this ship
    ==
  ::
  ++  refresh-catalog-form
    |=  provider=ai-provider
    ^-  manx
    ;form
      =data-key-actions  ""
      =method   "post"
      =action   "/apps/seer/actions/refresh-catalog"
      =hx-post  "/apps/seer/actions/refresh-catalog"
      =hx-swap  "outerHTML"
      ;input(type "hidden", name "provider", value (trip provider));
      ;input(type "hidden", name "return", value "settings");
      ;button.secondary(type "submit"): Refresh model list
    ==
  ::
  ++  import-account-details
    |=  [provider=ai-provider label=tape]
    ^-  manx
    =/  file=tape
      ?:  =(%codex provider)  "~/.codex/auth.json"
      "~/.claude/.credentials.json"
    =/  extra=tape
      ?:  =(%codex provider)  ""
      "the value printed by claude setup-token, "
    ;details.technical(data-persist "login|{(trip provider)}|import")
      ;summary: Paste credentials instead
      ;p.muted: Paste {file}, {extra}or an API key. This ship stores and uses the credentials for {label}.
      ;form
        =data-key-form  ""
        =method   "post"
        =action   "/apps/seer/actions/import-account"
        =hx-post  "/apps/seer/actions/import-account"
        =hx-swap  "outerHTML"
        ;input(type "hidden", name "provider", value (trip provider));
        ;input(type "hidden", name "return", value "settings");
        ;label
          ;span: Credentials
          ;textarea(name "credentials", rows "4", required "", autocomplete "off", spellcheck "false");
        ==
        ;button.secondary(type "submit"): Save credentials on this ship
      ==
    ==
  ::
  ++  login-cancel-form
    |=  [req=login-request return=@t label=tape]
    ^-  manx
    ;form
      =data-key-actions  ""
      =method   "post"
      =action   "/apps/seer/actions/cancel-login"
      =hx-post  "/apps/seer/actions/cancel-login"
      =hx-swap  "outerHTML"
      ;input(type "hidden", name "login-id", value (trip id.req));
      ;input(type "hidden", name "return", value (trip return));
      ;button.secondary(type "submit"): {label}
    ==
  ::
  ++  login-status-card
    |=  [label=tape req=login-request return=@t message=tape]
    ^-  manx
    ;article.panel(data-key-item "login|{(trip provider.req)}", tabindex "-1")
      ;h3: {label}
      ;p.muted: {message}
      ;+  (login-cancel-form req return "Cancel")
    ==
  ::
  ++  login-done-card
    |=  $:  provider=ai-provider
            label=tape
            account=account-view
            req=login-request
            return=@t
        ==
    ^-  manx
    ;article.panel.provider(data-key-item "login|{(trip provider)}", tabindex "-1")
      ;h3: {label}
      ;+  (account-summary provider `account)
      ;+  (refresh-catalog-form provider)
      ;details.technical
        ;summary: Manage sign-in
        ;div.disclosure-body
          ;+  (logout-form provider)
          ;+  (login-cancel-form req return "Dismiss")
        ==
      ==
      ;+  (import-account-details provider label)
    ==
  ::
  ++  login-failure-tape
    |=  [label=tape req=login-request]
    ^-  tape
    =/  reason=@tas  `@tas`message.req
    ?+  reason
        "Sign-in did not complete. Try again, and finish every step on the {label} page."
      %cancelled
        "Cancelled."
      %expired
        "The sign-in code expired before it was used. Start again."
      %device-auth-disabled
        "Device code sign-in is turned off for this ChatGPT account. Turn it on under Security in the ChatGPT settings, then try again."
      %denied
        "{label} rejected this sign-in. Start again and approve access when asked."
      %unreachable
        "{label} could not be reached from this ship. Check the ship's network connection, then try again."
      %invalid-login-challenge
        "{label} returned sign-in instructions this ship could not use. Try again."
    ==
  ::
  ++  login-failed-card
    |=  [label=tape req=login-request return=@t]
    ^-  manx
    ;article.panel(data-key-item "login|{(trip provider.req)}", tabindex "-1")
      ;h3: {label}
      ;p.proposal-conflict: {(login-failure-tape label req)}
      ;form
        =data-key-actions  ""
        =method   "post"
        =action   "/apps/seer/actions/retry-login"
        =hx-post  "/apps/seer/actions/retry-login"
        =hx-swap  "outerHTML"
        ;input(type "hidden", name "login-id", value (trip id.req));
        ;input(type "hidden", name "return", value (trip return));
        ;button(type "submit"): Try again
      ==
      ;+  (login-cancel-form req return "Dismiss")
    ==
  ::
  ++  login-challenge-card
    |=  [label=tape req=login-request return=@t]
    ^-  manx
    ?:  =(%claude provider.req)
      (claude-login-challenge label req return)
    (codex-login-challenge label req return)
  ::
  ::  device flow: the person enters the code on the provider's page and
  ::  the ship polls until the provider confirms.
  ++  codex-login-challenge
    |=  [label=tape req=login-request return=@t]
    ^-  manx
    ;article.panel(data-key-item "login|{(trip provider.req)}", tabindex "-1")
      ;h3: {label}
      ;p.muted: Open the sign-in page, enter this one-time code, and approve access. This ship finishes the sign-in once {label} confirms.
      ;a.button.secondary
        =data-key-actions  ""
        =href    (trip auth-url.req)
        =target  "_blank"
        =rel     "noopener noreferrer"
        Open sign-in page
      ==
      ;p.meta
        ;code: {(trip user-code.req)}
      ==
      ;+  ?~  deadline.req  ;span.hidden;
          ;p.muted
            ;+  ;/("This code expires at ")
            ;+  (local-time u.deadline.req)
            ;+  ;/(".")
          ==
      ;p.muted: This page updates on its own.
      ;+  (login-cancel-form req return "Cancel")
    ==
  ::
  ::  paste-back flow: the callback page shows code#state; the ship
  ::  checks the state and exchanges the code itself.
  ++  claude-login-challenge
    |=  [label=tape req=login-request return=@t]
    ^-  manx
    =/  authorize-copy=tape
      ;:  weld
        "Open the sign-in page and authorize the account. "
        "The page that follows shows a one-time code; paste it here to finish."
      ==
    =/  code-attrs=mart
      :~  [%name "code"]
          [%id (weld "login-code-" (trip id.req))]
          [%hx-preserve "true"]
          [%required ""]
          [%autocomplete "off"]
          [%spellcheck "false"]
          [%placeholder "Paste the one-time code"]
      ==
    ;article.panel(data-key-item "login|{(trip provider.req)}", tabindex "-1")
      ;h3: {label}
      ;p.muted: {authorize-copy}
      ;a.button.secondary
        =data-key-actions  ""
        =href    (trip auth-url.req)
        =target  "_blank"
        =rel     "noopener noreferrer"
        Open sign-in page
      ==
      ;form
        =data-key-actions  ""
        =method   "post"
        =action   "/apps/seer/actions/submit-login-code"
        =hx-post  "/apps/seer/actions/submit-login-code"
        =hx-swap  "outerHTML"
        ;input(type "hidden", name "login-id", value (trip id.req));
        ;input(type "hidden", name "return", value (trip return));
        ;label
          ;span: One-time code
          ;+  [[%input code-attrs] ~]
        ==
        ;button(type "submit"): Complete sign-in
      ==
      ;+  (login-cancel-form req return "Cancel")
    ==
  ::
  ++  grade-form
    |=  [rev=review revision=@t box=@ grade=recall-grade label=tape key=tape]
    ^-  manx
    =/  value  (trip grade)
    =/  next=@  ?:(=(grade %again) 0 ?:(?&(=(grade %easy) =(box 0)) 2 +(box)))
    =/  interval=tape
      ?:  loader  ""
      ?:  (gte next 4)  ""
      (snag next `(list tape)`~["5 sec" "15 min" "1 day" "6 days"])
    ;form.grade
      =method           "post"
      =action           "/apps/seer/actions/conditional-answer"
      =hx-post          "/apps/seer/actions/conditional-answer"
      =hx-target        "#seer-app"
      =hx-select        "#seer-app"
      =hx-swap          "outerHTML show:top"
      =hx-disabled-elt  ".grade-row button"
      =data-grade       value
      ;input(type "hidden", name "owner", value (scow %p who.rev));
      ;input(type "hidden", name "stack", value (tas-tape stack.rev));
      ;input(type "hidden", name "item", value (tas-tape item.rev));
      ;input(type "hidden", name "head-revision", value (trip revision));
      ;input(type "hidden", name "answer", value value);
      ;button(type "submit", class (weld "grade-btn grade-" value))
        ;span.grade-name: {label}
        ;+  ?:  =("" interval)  ;span.hidden;
            ;span.interval: {interval}
        ;kbd.key-hint(aria-hidden "true"): {key}
      ==
    ==
  ::
  ++  stacks-page
    ^-  manx
    =/  rows  ~(tap by stacks)
    ;section
      ;header.page-head.library-head
        ;h1: Library
        ;div.library-actions
          ;button.secondary(type "button", popovertarget "create"): New stack
          ;+  ?~  reviews  ;span.hidden;
              ;a.button(href "/apps/seer/review"): Review {(scow %ud (lent reviews))}
        ==
      ==
      ;+  (creation-popup "New stack" new-stack-form)
      ;+  ?~  rows  ;p.empty: Create a stack to add cards.
          ;div.piles
            ;*  %+  turn  rows
                |=  [name=@tas =stack]
                (stack-card our name stack)
          ==
    ==
  ::
  ++  subscriptions-page
    ^-  manx
    =/  rows  ~(tap by subscriptions)
    ;section
      ;header.page-head.library-head
        ;h1: Shared
        ;button.secondary(type "button", popovertarget "create"): Follow a stack
      ==
      ;+  (creation-popup "Follow a stack" subscription-form)
      ;+  ?~  rows  ;p.empty: Follow a public stack by ship and stack ID.
          ;div.piles
            ;*  %+  turn  rows
                |=  [[owner=@p name=@tas] =stack]
                (stack-card owner name stack)
          ==
    ==
  ::
  ++  creation-popup
    |=  [title=tape form=manx]
    ^-  manx
    ;section#create.creation(popover "auto", aria-labelledby "create-title")
      ;header
        ;h2#create-title: {title}
        ;button.secondary(type "button", popovertarget "create", popovertargetaction "hide"): Cancel
      ==
      ;+  form
    ==
  ::
  ::  FNV-1a on the address bytes, with the same unsigned wrap as iOS.
  ++  stack-ink
    |=  [owner=@p name=@tas]
    ^-  tape
    =/  bytes  "{(scow %p owner)}/{(tas-tape name)}"
    =/  hash=@  14.695.981.039.346.656.037
    |-  ^-  tape
    ?~  bytes
      (snag (mod hash 6) `(list tape)`~["moss" "indigo" "plum" "ochre" "teal" "brick"])
    $(bytes t.bytes, hash (end [3 8] (mul (mix hash i.bytes) 1.099.511.628.211)))
  ::
  ++  stack-facts
    |=  [count=@ud due=@ud owner=@p]
    ^-  manx
    ;div.stack-facts
      ;span: {(card-count count)}
      ;+  ?:  =(due 0)  ;span.hidden;
          ;span.due: {(scow %ud due)} due
      ;+  ?:  =(owner our)  ;span.hidden;
          ;span: from {(scow %p owner)}
    ==
  ::
  ++  stack-card
    |=  [owner=@p name=@tas =stack]
    ^-  manx
    =/  count=@ud  ~(wyt by items.stack)
    =/  due  (fall (~(get by due-by-stack) [owner name]) 0)
    ;article.pile(data-ink (stack-ink owner name))
      ;a.stack-link(href (stack-url owner name), data-key-item "stack|{(scow %p owner)}|{(tas-tape name)}")
        ;div.stack-name
          ;h2(dir "auto"): {(stack-title stack)}
          ;+  (stack-facts count due owner)
        ==
        ;+  ?:  =(count 0)  ;span.hidden;
            ;progress(max (a-co:co count), value (a-co:co (sub count (min count due))), aria-label "Cards not due");
      ==
    ==
  ::
  ++  card-count
    |=  n=@ud
    ^-  tape
    ?:  =(n 1)  "1 card"
    "{(scow %ud n)} cards"
  ::
  ++  stack-page
    |=  [owner=@p name=@tas]
    ^-  manx
    =/  maybe-stack  (lookup-stack owner name)
    ?~  maybe-stack
      ;section.empty
        ;h1: Stack unavailable
        ;p: This stack is missing or the link is invalid.
        ;a.button.secondary(href "/apps/seer/stacks"): Back to library
      ==
    =/  selected=stack  u.maybe-stack
    =/  item-count=@ud  ~(wyt by items.selected)
    =/  has-cards=?  (gth item-count 0)
    =/  due  (fall (~(get by due-by-stack) [owner name]) 0)
    ;section.stack-page
      ;+  ?:  =(owner our)
            ;a.breadcrumb(href "/apps/seer/stacks"): Library
          ;a.breadcrumb(href "/apps/seer/subscriptions"): Shared
      ;div.stack-head
        ;div.page-copy
          ;h1: {(stack-title selected)}
          ;+  (stack-facts item-count due owner)
        ==
        ;div.stack-tools
          ;+  (stack-actions owner name has-cards)
          ;details.stack-menu(data-persist "options|{(scow %p owner)}|{(tas-tape name)}")
            ;summary.button.secondary: More
            ;div.stack-options
              ;+  ?.  =(owner our)  ;span.hidden;
                  ;a.quiet-link(href "/apps/seer/inbox#change-request", hx-boost "false"): Request rename in Inbox
              ;+  (context-panel owner name ~)
              ;+  ?.  =(owner our)  ;span.hidden;
                  (shared-clay-panel owner name)
              ;+  ?.  =(owner our)  ;span.hidden;
                  (delete-stack-form name)
            ==
          ==
        ==
      ==
      ;div.stack-layout
        ;+  (card-list owner name selected)
      ==
    ==
  ::
  ++  stack-actions
    |=  [owner=@p name=@tas has-cards=?]
    ^-  manx
    ?:  =(owner our)
      ?.  has-cards
        ;span.hidden;
      ;form.inline
        =method   "post"
        =action   "/apps/seer/actions/review-stack"
        =hx-post  "/apps/seer/actions/review-stack"
        ;input(type "hidden", name "stack", value (tas-tape name));
        ;button(type "submit"): Review
      ==
    ;form.inline
      =method   "post"
      =action   "/apps/seer/actions/copy-stack"
      =hx-post  "/apps/seer/actions/copy-stack"
      ;input(type "hidden", name "owner", value (scow %p owner));
      ;input(type "hidden", name "stack", value (tas-tape name));
      ;button(type "submit"): Copy stack
    ==
  ::
  ++  card-list
    |=  [owner=@p name=@tas =stack]
    ^-  manx
    =/  rows=(list [@tas item])
      %+  sort  ~(tap by `(map @tas item)`items.stack)
      |=  [a=[@tas item] b=[@tas item]]
      (aor -.a -.b)
    ::  Group this stack's questions once. +reel prepends from the
    ::  right so each card keeps the history order of +card-questions.
    =/  history=(jar @tas [@tas card-question])
      %+  reel  ~(tap by questions)
      |=  [row=[@tas job=card-question] acc=(jar @tas [@tas card-question])]
      ?.  ?&(=(owner owner.job.row) =(name stack.job.row))  acc
      (~(add ja acc) card.job.row row)
    ;div.item-list
      ;+  ?.  =(owner our)  ;span.hidden;
          ;details.card-composer(name "inspector")
            ;summary.add-card-trigger.button.secondary: Add card
            ;div.item-detail
              ;+  (add-card-form name)
            ==
          ==
      ;+  ?^  rows  ;span.hidden;
          ;p.empty: This stack has no cards.
      ;*
      %+  turn  rows
      |=  [item-name=@tas =item]
      (item-row owner name item-name item (~(get ja history) item-name))
    ==
  ::
  ++  shared-clay-panel
    |=  [owner=@p stack-name=@tas]
    ^-  manx
    =/  rows=(list [pax=path entry=shared-entry])  ~(tap by shared)
    =/  count=@ud  (lent rows)
    =/  owner-tape=tape  (scow %p owner)
    =/  stack-tape=tape  (tas-tape stack-name)
    =/  empty-copy=tape
      ;:  weld
        "Nothing shared yet. Share a desk-first path like "
        "/base/doc/notes/md."
      ==
    =/  path-attrs=mart
      :~  [%name "path"]
          [%maxlength "2048"]
          [%placeholder "/base/doc/notes/md"]
          [%autocomplete "off"]
          [%autocapitalize "none"]
          [%spellcheck "false"]
      ==
    ;details.context-panel.shared-panel
      ;summary.context-summary
        ;span.context-summary-copy
          ;span.context-title: Sharing
          ;span.context-purpose: Files any ship can read.
        ==
        ;span.context-count: {(scow %ud count)} shared
      ==
      ;div.context-body
        ;+  ?~  rows
              ;p.context-empty: {empty-copy}
            ;ul.clay-browse
              ;*  %+  turn  rows
                  |=  [pax=path entry=shared-entry]
                  ^-  manx
                  ;li
                    ;span.clay-file: {(trip label.entry)}
                    ;form.inline
                      =method   "post"
                      =action   "/apps/seer/actions/unshare-clay-context"
                      =hx-post  "/apps/seer/actions/unshare-clay-context"
                      ;input(type "hidden", name "owner", value owner-tape);
                      ;input(type "hidden", name "stack", value stack-tape);
                      ;input(type "hidden", name "path", value (spud pax));
                      ;button.secondary(type "submit"): Unshare
                    ==
                  ==
            ==
        ;form.context-form
          =method   "post"
          =action   "/apps/seer/actions/share-clay-context"
          =hx-post  "/apps/seer/actions/share-clay-context"
          ;input(type "hidden", name "owner", value owner-tape);
          ;input(type "hidden", name "stack", value stack-tape);
          ;label
            ;span: desk-first path
            ;+  [[%input path-attrs] ~]
          ==
          ;button(type "submit"): Share publicly
        ==
      ==
    ==
  ::
  ++  new-stack-form
    ^-  manx
    =/  name-attrs=mart
      :~  [%name "name"]
          [%required ""]
          [%pattern "[a-z][a-z0-9\\-]*"]
          [%placeholder "urbit-basics"]
          [%autocomplete "off"]
          [%autocapitalize "none"]
          [%spellcheck "false"]
      ==
    ;form
      =method   "post"
      =action   "/apps/seer/actions/new-stack"
      =hx-post  "/apps/seer/actions/new-stack"
      =data-slug  "stack"
      ;label
        ;span: Name
        ;input(name "title", required "", autofocus "");
      ==
      ;details.address
        ;summary
          ;span: Change address
          ;output(data-address "");
        ==
        ;label
          ;span: Address
          ;+  [[%input name-attrs] ~]
        ==
      ==
      ;button(type "submit"): Create stack
    ==
  ::
  ++  subscription-form
    ^-  manx
    =/  ship-attrs=mart
      :~  [%name "ship"]
          [%autofocus ""]
          [%required ""]
          [%pattern "~[a-z\\-]+"]
          [%placeholder "~sampel-palnet"]
          [%autocomplete "off"]
          [%autocapitalize "none"]
          [%spellcheck "false"]
      ==
    =/  stack-attrs=mart
      :~  [%name "stack"]
          [%required ""]
          [%pattern "[a-z][a-z0-9\\-]*"]
          [%placeholder "urbit-basics"]
          [%autocomplete "off"]
          [%autocapitalize "none"]
          [%spellcheck "false"]
      ==
    ;form
      =method   "post"
      =action   "/apps/seer/actions/import"
      =hx-post  "/apps/seer/actions/import"
      ;div.two
        ;label
          ;span: Ship
          ;+  [[%input ship-attrs] ~]
        ==
        ;label
          ;span: Stack ID
          ;+  [[%input stack-attrs] ~]
        ==
      ==
      ;button(type "submit"): Follow stack
    ==
  ::
  ++  add-card-form
    |=  name=@tas
    ^-  manx
    =/  card-attrs=mart
      :~  [%name "name"]
          [%required ""]
          [%pattern "[a-z][a-z0-9\\-]*"]
          [%placeholder "what-is-nock"]
          [%autocomplete "off"]
          [%autocapitalize "none"]
          [%spellcheck "false"]
      ==
    ;form.card-form(data-slug "card")
      =method   "post"
      =action   "/apps/seer/actions/new-item"
      =hx-post  "/apps/seer/actions/new-item"
      ;input(type "hidden", name "stack", value (tas-tape name));
      ;label
        ;span: Front
        ;textarea(name "front", required "");
      ==
      ;label
        ;span: Back
        ;textarea(name "back", required "");
      ==
      ;label
        ;span: Title
        ;input(name "title", required "");
      ==
      ;details.address
        ;summary
          ;span: ID
          ;output(data-address "");
        ==
        ;label
          ;span: Card ID
          ;+  [[%input card-attrs] ~]
        ==
      ==
      ;button(type "submit"): Add card
    ==
  ::
  ++  delete-stack-form
    |=  name=@tas
    ^-  manx
    ;form.inline(hx-confirm "Delete this stack and all of its cards?")
      =method     "post"
      =action     "/apps/seer/actions/delete-stack"
      =hx-post    "/apps/seer/actions/delete-stack"
      ;input(type "hidden", name "stack", value (tas-tape name));
      ;button.danger(type "submit"): Delete stack
    ==
  ::
  ++  item-row
    |=  [owner=@p stack-name=@tas item-name=@tas =item history=(list [@tas card-question])]
    ^-  manx
    =/  card-key=tape
      ;:  weld
        "{(scow %p owner)}|"
        "{(tas-tape stack-name)}|"
        "{(tas-tape item-name)}"
      ==
    ;details.item
      =name          "inspector"
      =data-persist  "card|{card-key}"
      ;summary.item-summary
        ;span.item-copy
          ;span.item-title(dir "auto"): {(trip title.content.item)}
          ;span.item-snippet(dir "auto"): {(trip (form-snippet:effects back.content.item))}
        ==
      ==
      ;div.item-detail
        ;div.card-content
          ;div.prompt(dir "auto"): {(trip (clean-body:effects front.content.item))}
          ;div.answer(dir "auto"): {(trip (clean-body:effects back.content.item))}
        ==
        ;+  (item-actions owner stack-name item-name)
        ;+  (context-panel owner stack-name `item-name)
        ;details.card-assistant
          =data-persist  "assistant|{card-key}"
          ;summary: Assistant
          ;+  (question-panel owner stack-name item-name history (stack-url owner stack-name) 'stack')
        ==
      ==
    ==
  ::
  ++  poll-region
    |=  [id=tape url=tape waiting=? body=manx]
    ^-  manx
    ::  Group separators in %ux are class selectors in a CSS id.
    =.  id  (skip id |=(c=@t =('.' c)))
    ?.  waiting
      ;div.poll-region(id id)
        ;+  body
      ==
    ;div.poll-region
      =id             id
      =hx-get         url
      =hx-trigger     "every 2s"
      =hx-target      "this"
      =hx-select      "#{id}"
      =hx-select-oob  ?:(review-active "#assistant-status,#review-count" "#inbox-count,#review-count")
      =hx-disinherit  "hx-select-oob"
      =hx-swap        "outerHTML"
      =hx-push-url    "false"
      =hx-indicator   "this"
      ;div(hx-target "#seer-app", hx-select "#seer-app", hx-swap "outerHTML show:top", hx-indicator "#request-status")
        ;+  body
      ==
    ==
  ::
  ++  context-panel
    |=  [owner=@p stack-name=@tas card=(unit @tas)]
    ^-  manx
    =/  rows
      (ordered-contexts (~(get ja panel-sources) [%stack owner stack-name card]))
    =/  scope-key=tape
      ?~(card "stack" "card|{(tas-tape u.card)}")
    =/  persist-key=tape
      "context|{(scow %p owner)}|{(tas-tape stack-name)}|{scope-key}"
    ;details.context-panel
      =data-persist  persist-key
      ;*  (context-panel-body owner stack-name card rows)
    ==
  ::
  ++  context-panel-body
    |=  $:  owner=@p
            stack-name=@tas
            card=(unit @tas)
            rows=(list [@tas context-source])
        ==
    ^-  (list manx)
    =/  card-scope=?  ?=(^ card)
    =/  count=@ud  (lent rows)
    =/  panel-title=tape  ?:(card-scope "Card sources" "Stack sources")
    =/  empty-copy=tape
      ;:  weld
        "Add a note, file, or web page "
        "for the assistant to use as a reference."
      ==
    =/  source-word=tape  ?:(=(count 1) "source" "sources")
    =/  attached=(set @t)
      %-  silt
      %+  turn  rows
      |=  [context-id=@tas source=context-source]
      ^-  @t
      locator.source
    :~
      ;summary.context-summary
        ;span.context-summary-copy
          ;span.context-title: {panel-title}
        ==
        ;span.context-count: {(scow %ud count)} {source-word}
      ==
      ;div.context-body
        ;+
        ?~  rows
          ;p.context-empty: {empty-copy}
        %:  poll-region
          "sources-{(scow %ux (sham [owner stack-name card]))}"
          (stack-url owner stack-name)
          (contexts-waiting rows)
          ;div.context-list
            ;*  %+  turn  rows
                |=  [context-id=@tas source=context-source]
                (context-source-row context-id source attached)
          ==
        ==
        ;+  (context-source-form owner stack-name card)
      ==
    ==
  ::
  ++  context-source-row
    |=  [context-id=@tas source=context-source attached=(set @t)]
    ^-  manx
    =/  members=(list @t)
      ?.  ?&(?=(%stack -.scope.source) =(%clay kind.source))  ~
      ?~  snapshot.source  ~
      =/  snap  (~(get by snapshots.evidence) u.snapshot.source)
      ?~  snap  ~
      ?.  =(%listing coverage.u.snap)  ~
      =/  body  (context-body:seer source evidence)
      ?~(body ~ (manifest-members u.body))
    =/  context-tape=tape  (tas-tape context-id)
    =/  gone-copy=tape  "Original file removed. Saved copy available."
    =/  stale-copy=tape  "Files have changed. Refresh to check for updates."
    =/  remove-confirm=tape  "Remove this source from future requests?"
    =/  remove-label=tape  "Remove {(trip label.source)}"
    ;article.context-source
      ;div.context-source-copy
        ;div.context-source-head
          ;strong.context-source-title: {(trip label.source)}
          ;span.context-kind: {(context-kind-name kind.source)}
        ==
        ;+
        ?:  =(0 (met 3 locator.source))
          ;span.hidden;
        ;div.context-locator: {(trip locator.source)}
        ;div.context-source-status
          =data-status  (trip status.source)
          ;span: {(context-status-name status.source)}
        ==
        ;+  =/  badge  (~(get by stale) context-id)
            ?~  badge  ;span.hidden;
            ?:  =(%gone u.badge)
              ;span.context-stale(data-stale "gone"): {gone-copy}
            ;span.context-stale(data-stale "stale"): {stale-copy}
        ;+
        ?:  ?&  =(%failed status.source)
                !=(0 (met 3 error.source))
            ==
          ;details.technical
            ;summary: Loading error details
            ;p.readable-text: {(trip error.source)}
          ==
        ;span.hidden;
        ;+  ?~  members  ;span.hidden;
            (member-list source attached members)
        ;+  (context-policy source)
        ;+  (work-panel [%context our %root context-id] 'inbox')
      ==
      ;div.context-source-actions
        ;+  ?.  ?&(=(%web kind.source) =(%failed status.source))
              ;span.hidden;
            ;form.inline
              =method   "post"
              =action   "/apps/seer/actions/retry-context-source"
              =hx-post  "/apps/seer/actions/retry-context-source"
              ;input(type "hidden", name "context-id", value context-tape);
              ;*  (context-return-fields scope.source)
              ;button.secondary(type "submit"): Try loading again
            ==
        ;+  ?.  ?&  =(%clay kind.source)
                    !=(%pending status.source)
                ==
              ;span.hidden;
            ;form.inline
              =method   "post"
              =action   "/apps/seer/actions/refresh-context-source"
              =hx-post  "/apps/seer/actions/refresh-context-source"
              ;input(type "hidden", name "context-id", value context-tape);
              ;*  (context-return-fields scope.source)
              ;button.secondary(type "submit"): Refresh
            ==
        ;form.inline
          =hx-confirm  remove-confirm
          =method      "post"
          =action      "/apps/seer/actions/remove-context-source"
          =hx-post     "/apps/seer/actions/remove-context-source"
          ;input(type "hidden", name "context-id", value context-tape);
          ;*  (context-return-fields scope.source)
          ;button.secondary(type "submit", aria-label remove-label): Remove
        ==
      ==
    ==
  ::
  ::  +manifest-members: the paths a listing source names. a listing
  ::  carries no file bodies, so each path is offered for attachment.
  ::
  ++  manifest-members
    |=  content=@t
    ^-  (list @t)
    =/  lines=(list @t)  (to-wain:format content)
    ?~  lines  ~
    ?.  =('=== listing ' (end [3 12] i.lines))  ~
    %+  skim  t.lines
    |=  line=@t
    =('/' (end 3 line))
  ::
  ++  member-list
    |=  [source=context-source attached=(set @t) members=(list @t)]
    ^-  manx
    ::  Listing rows already include the directory, relative to the desk.
    =/  root=@t
      =/  pax  (parse-clay-path:seer locator.source)
      ?.  ?=([~ @ @ *] pax)  ''
      ?.  =('~' (end 3 i.u.pax))  ''
      (crip (spud [i.u.pax i.t.u.pax ~]))
    =/  total=@ud  (lent members)
    =/  shown=(list @t)  (scag 200 `(list @t)`members)
    =/  summary-copy=tape
      ?:  =(total 1)  "1 file · attach if needed"
      ?:  =(total (lent shown))
        "{(scow %ud total)} files · attach the ones you need"
      "{(scow %ud (lent shown))} of {(scow %ud total)} files · attach the ones you need"
    ;details.context-members
      ;summary.context-members-summary
        ;+  ;/  summary-copy
      ==
      ;div.context-member-list
        ;*  %+  turn  shown
            |=  member=@t
            (member-row source attached member (cat 3 root member))
      ==
    ==
  ::
  ++  member-row
    |=  [source=context-source attached=(set @t) member=@t loc=@t]
    ^-  manx
    ?>  ?=(%stack -.scope.source)
    =/  card-value=tape  ?~(card.scope.source "" (tas-tape u.card.scope.source))
    ;div.context-member
      ;span.context-member-path: {(trip member)}
      ;+  ?:  (~(has in attached) loc)
            ;span.context-member-on: attached
          ;form.inline
            =method   "post"
            =action   "/apps/seer/actions/add-context-source"
            =hx-post  "/apps/seer/actions/add-context-source"
            ;input(type "hidden", name "owner", value (scow %p owner.scope.source));
            ;input(type "hidden", name "stack", value (tas-tape stack.scope.source));
            ;input(type "hidden", name "card", value card-value);
            ;input(type "hidden", name "kind", value "clay");
            ;input(type "hidden", name "locator", value (trip loc));
            ;button.icon-button
              =type        "submit"
              =title       "Attach this file"
              =aria-label  "Attach {(trip member)}"
              ;+  ;/  "+"
            ==
          ==
    ==
  ::
  ++  clay-picker-block
    |=  $:  card=(unit @tas)
            clay-active=?
            page-base=tape
            owner=@p
            stack-name=@tas
        ==
    ^-  manx
    ?^  card  ;span.hidden;
    =/  sel-desk=@t
      =/  from-page=@t
        ?:  ?=(%stack-browse -.page)
          desk.page
        ''
      ?.  =('' from-page)  from-page
      ?~  recents  ''
      =/  segs=(unit path)
        %+  rush  i.recents
        ;~(pfix fas (more fas (cook crip (star ;~(less fas prn)))))
      ?~  segs  ''
      ?.  ?=([@ @ *] u.segs)  ''
      `@t`i.t.u.segs
    =/  q-val=tape
      ?:(?=(%stack-browse -.page) (trip q.page) "")
    =/  search-attrs=mart
      :~  [%name "q"]
          [%value q-val]
          [%placeholder "type to filter"]
          [%autocomplete "off"]
          [%autocapitalize "none"]
          [%spellcheck "false"]
      ==
    ;div.clay-picker
      =data-clay-picker  ""
      ;form.clay-search
        =method      "get"
        =action      page-base
        =hx-get      "/apps/seer/clay-browse"
        =hx-target   "#clay-results-box"
        =hx-swap     "innerHTML"
        =hx-select   "ul.clay-results"
        =hx-trigger  "submit, change from:find select"
        ;input(type "hidden", name "return", value page-base);
        ;label
          ;span: desk
          ;select(name "desk")
            ;option(value ""): choose a desk
            ;*  %+  turn  desks
                |=  dek=@tas
                ^-  manx
                ?:  =(sel-desk dek)
                  ;option(value (trip dek), selected ""): {(trip dek)}
                ;option(value (trip dek)): {(trip dek)}
          ==
        ==
        ;label
          ;span: search
          ;+  [[%input search-attrs] ~]
        ==
        ;noscript
          ;button.secondary(type "submit"): Load files
        ==
      ==
      ;div#clay-results-box
        ;+  ?~  picker  ;span.hidden;
            (clay-results our page-base [dek total files]:u.picker)
      ==
      ;+  (remote-clay-panel clay-active page-base owner stack-name)
    ==
  ::
  ++  remote-clay-panel
    |=  [clay-active=? page-base=tape owner=@p stack-name=@tas]
    ^-  manx
    =/  remote-value=tape
      ?:  &(clay-active ?=(%stack-browse -.page))
        (trip remote.page)
      ""
    =/  rship=(unit @p)
      ?:  =("" remote-value)  ~
      (slaw %p (crip remote-value))
    =/  unreachable-copy=tape
      ;:  weld
        "{remote-value} shares nothing there, or it could not "
        "be reached. Try again in a moment."
      ==
    =/  ship-attrs=mart
      :~  [%name "ship"]
          [%value remote-value]
          [%placeholder "~sampel-palnet"]
          [%autocomplete "off"]
          [%autocapitalize "none"]
          [%spellcheck "false"]
      ==
    ;div.clay-remote
      ;form.inline
        =method   "post"
        =action   "/apps/seer/actions/browse-remote-manifest"
        =hx-post  "/apps/seer/actions/browse-remote-manifest"
        ;input(type "hidden", name "owner", value (scow %p owner));
        ;input(type "hidden", name "stack", value (tas-tape stack-name));
        ;label
          ;span: another ship's shared files
          ;+  [[%input ship-attrs] ~]
        ==
        ;button.secondary(type "submit"): Browse ship
      ==
      ;+  ?~  rship  ;span.hidden;
          =/  entry  (~(get by remotes) u.rship)
          =/  poll-url=tape  "{page-base}?remote={remote-value}"
          =/  waiting=?  ?&(?=(^ entry) =(0 rev.u.entry) !=(*@da at.u.entry))
          %-  poll-region
          :-  "remote-files"
          :-  poll-url
          :-  waiting
          ?:  waiting
            ;p.muted
              ;+  ;/("Asking {remote-value} for its shared files... ")
              ;a(href poll-url): Check again
            ==
          ?~  entry  ;p.muted: {unreachable-copy}
          ?:  =(0 rev.u.entry)  ;p.muted: {unreachable-copy}
          ?~  entries.u.entry
            ;p.muted: {remote-value} shares nothing right now.
          ;ul.clay-browse
            ;*  %+  turn  entries.u.entry
                |=  [pax=path label=@t mark=@tas size=@ud]
                ^-  manx
                =/  loc=tape  "/{remote-value}{(spud pax)}"
                ;li
                  ;a.clay-file
                    =href          "{page-base}?pick={loc}"
                    =data-locator  loc
                    =hx-boost      "false"
                    ;+  ;/  (trip label)
                  ==
                ==
          ==
    ==
  ::
  ++  context-source-form
    |=  [owner=@p stack-name=@tas card=(unit @tas)]
    ^-  manx
    =/  card-value=tape  ?~(card "" (tas-tape u.card))
    =/  clay-active=?
      ?&  ?=(%stack-browse -.page)
          ?=(~ card)
          =(owner owner.page)
          =(stack-name name.page)
      ==
    =/  pick-value=tape
      ?:  &(clay-active ?=(%stack-browse -.page))
        (trip pick.page)
      ""
    =/  page-base=tape
      "/apps/seer/stack/{(trip (scot %p owner))}/{(tas-tape stack-name)}"
    =/  clay-example=tape
      "/{(trip (scot %p our))}/base/gen/hood/hi/hoon"
    =/  owner-tape=tape  (scow %p owner)
    =/  stack-tape=tape  (tas-tape stack-name)
    =/  note-attrs=mart
      :~  [%name "content"]
          [%maxlength "131072"]
          :-  %placeholder
          ;:  weld
            "Paste the notes or reference text "
            "the assistant should use."
          ==
      ==
    =/  locator-attrs=mart
      :~  [%name "locator"]
          [%maxlength "2048"]
          [%value pick-value]
          [%placeholder clay-example]
          [%autocomplete "off"]
          [%autocapitalize "none"]
          [%spellcheck "false"]
      ==
    =/  accept-types=tape
      ;:  weld
        ".txt,.md,.markdown,.org,.json,.csv,.tsv,.html,.htm,"
        ".xml,.hoon,.js,.mjs,.ts,.tsx,.jsx,.py,.rs,.go,.toml,"
        ".yaml,.yml,text/*,application/json"
      ==
    =/  file-attrs=mart
      :~  [%type "file"]
          [%data-context-file ""]
          [%disabled ""]
          [%accept accept-types]
      ==
    =/  hidden-locator-attrs=mart
      :~  [%type "hidden"]
          [%name "locator"]
          [%disabled ""]
          [%data-context-file-locator ""]
      ==
    =/  hidden-content-attrs=mart
      :~  [%name "content"]
          [%hidden ""]
          [%disabled ""]
          [%data-context-file-content ""]
      ==
    =/  web-attrs=mart
      :~  [%type "url"]
          [%name "web-locator"]
          [%maxlength "2048"]
          [%placeholder "https://example.com/reference"]
      ==
    =/  web-copy=tape
      ;:  weld
        "This ship fetches readable text from the page "
        "and stores the snapshot."
      ==
    =/  form-body=manx
      ;form.context-form
        =data-context-form  ""
        =method             "post"
        =action             "/apps/seer/actions/add-context-source"
        =hx-post            "/apps/seer/actions/add-context-source"
        ;input(type "hidden", name "owner", value owner-tape);
        ;input(type "hidden", name "stack", value stack-tape);
        ;input(type "hidden", name "card", value card-value);
        ;div.context-type-row
          ;label
            ;span: source
            ;select
              =name               "kind"
              =data-context-type  ""
              ;option(value "note"): Note
              ;+  ?.  clay-active
                    ;option(value "clay"): Ship file
                  ;option(value "clay", selected ""): Ship file
              ;option(value "file", disabled ""): Local file
              ;option(value "web"): Web page
            ==
          ==
          ;label
            ;span: name · optional
            ;input(name "label", maxlength "240", placeholder "Research notes");
          ==
        ==
        ;noscript
          ;p.muted: Local files need JavaScript. Paste text as a note.
        ==
        ;div.context-fields(data-context-kind "note")
          ;label
            ;span: context
            ;+  [[%textarea note-attrs] ~]
          ==
        ==
        ;div.context-fields
          =data-context-kind  "clay"
          ;label
            ;span: ship file path
            ;+  [[%input locator-attrs] ~]
          ==
          ;+  ?~  recents  ;span.hidden;
              ;div.clay-recents
                ;*  %+  turn  recents
                    |=  loc=@t
                    ^-  manx
                    ;a.clay-file
                      =href          "{page-base}?pick={(trip loc)}"
                      =data-locator  (trip loc)
                      =hx-boost      "false"
                      ;+  ;/  (trip loc)
                    ==
              ==
          ;p.muted: Attach a text file from any desk on this ship.
        ==
        ;div.context-fields
          =data-context-kind  "file"
          =hidden             ""
          ;label.context-file-input
            ;span: local text file · 128 KB max
            ;+  [[%input file-attrs] ~]
            ;span(data-context-file-status "", aria-live "polite");
          ==
          ;+  [[%input hidden-locator-attrs] ~]
          ;+  [[%textarea hidden-content-attrs] ~]
        ==
        ;div.context-fields
          =data-context-kind  "web"
          ;label
            ;span: public URL
            ;+  [[%input web-attrs] ~]
          ==
          ;p.muted: {web-copy}
        ==
        ;button(type "submit", data-context-submit ""): Add source
      ==
    ?:  clay-active
      ;details.context-add
        =open  ""
        ;summary: Add source
        ;+  form-body
        ;+  (clay-picker-block card clay-active page-base owner stack-name)
      ==
    ;details.context-add
      ;summary: Add source
      ;+  form-body
      ;+  (clay-picker-block card clay-active page-base owner stack-name)
    ==
  ::
  ++  question-panel
    |=  $:  owner=@p
            stack-name=@tas
            item-name=@tas
            rows=(list [@tas card-question])
            poll-url=tape
            return=@t
        ==
    ^-  manx
    =/  question-attrs=mart
      :~  [%name "question"]
          [%required ""]
          [%placeholder "Ask about this card…"]
          [%id "ask-{(scow %p owner)}|{(tas-tape stack-name)}|{(tas-tape item-name)}"]
          [%hx-preserve "true"]
      ==
    ;section.ai-card
      ;+
      ?~  rows
        ;div.hidden;
      %:  poll-region
        "questions-{(scow %ux (sham [owner stack-name item-name]))}"
        poll-url
        (questions-waiting rows)
        ;div.ai-history.section
          ;*  %+  turn  rows
              |=  [question-id=@tas job=card-question]
              (question-row question-id job return)
        ==
      ==
      ;+  (scope-learning-panel [%stack owner stack-name `item-name])
      ;+
      ?~  available-models
        ;p.muted
          ;a(href "/apps/seer/settings"): Connect an assistant in Settings
          ;+  ;/(" to ask questions about this card.")
        ==
      ;form.ai-form.section
        =method   "post"
        =action   "/apps/seer/actions/ask-card"
        =hx-post  "/apps/seer/actions/ask-card"
        =hx-swap  "outerHTML"
        ;input(type "hidden", name "owner", value (scow %p owner));
        ;input(type "hidden", name "stack", value (tas-tape stack-name));
        ;input(type "hidden", name "item", value (tas-tape item-name));
        ;input(type "hidden", name "return", value (trip return));
        ;+  %-  context-picker
            %-  ordered-contexts
            %+  weld
              (~(get ja panel-sources) [%stack owner stack-name ~])
            (~(get ja panel-sources) [%stack owner stack-name `item-name])
        ;+  packet-budget-fields
        ;div.ai-form-row
          ;label
            ;span: Action
            ;select(name "mode")
              ;option(value "ask"): Ask a question
              ;+
              ?:  =(owner our)
                ;option(value "edit"): Edit this card now
              ;option(value "edit", disabled ""): Edit (your own cards only)
            ==
          ==
          ;label
            ;span: Your message
            ;+  [[%textarea question-attrs] ~]
          ==
          ;label
            ;span: Assistant
            ;+  assistant-picker
          ==
        ==
        ;div.ai-send
          ;p.muted: Sends this card, your message and selected sources. Your AI provider may charge for this request.
          ;button(type "submit"): Send request
        ==
      ==
    ==
  ::
  ++  context-picker
    |=  rows=(list [@tas context-source])
    ^-  manx
    ?~  rows
      ;div.hidden;
    =/  count=@ud  (lent rows)
    ;fieldset.context-picker
      ;legend: Sources to include
      ;div.context-choice-list
        ;*
        %+  turn  rows
        |=  [context-id=@tas source=context-source]
        =/  scope=tape
          ?.  ?=(%stack -.scope.source)  "draft"
          ?~(card.scope.source "stack" "card")
        =/  choice-attrs=mart
          :~  [%type "checkbox"]
              [%name (weld "context-" (tas-tape context-id))]
              [%value "1"]
              [%checked ""]
          ==
        ;label.context-choice(title (trip locator.source))
          ;+  [[%input choice-attrs] ~]
          ;span: {(trip label.source)}
          ;span.context-scope: {scope}
          ;span.context-scope: {(context-status-name status.source)}
        ==
      ==
    ==
  ::
  ++  question-row
    |=  [question-id=@tas job=card-question return=@t]
    ^-  manx
    =/  active=?
      ?|  =(%pending status.job)
          =(%working status.job)
      ==
    =/  packet=(unit context-packet)
      ?~  packet.job  ~
      (~(get by packets.evidence) u.packet.job)
    =/  context-count=@ud  ?~(packet 0 (lent entries.u.packet))
    =/  question-tape=tape  (tas-tape question-id)
    =/  context-meta=tape
      ?:  =(context-count 0)  ""
      ?:  =(context-count 1)
        " · 1 source"
      " · {(scow %ud context-count)} sources"
    =/  head-meta=tape
      ;:  weld
        "{(trip label.profile.job)}"
        context-meta
      ==
    ;article
      =class  "ai-turn"
      ;div.ai-head
        ;div.meta: {head-meta}
        ;+  ?.  =(%failed status.job)  ;span.hidden;
            ;span.proposal-conflict: Needs attention
      ==
      ;div.ai-question: {(trip prompt.job)}
      ;+  (work-panel [%question our %root question-id] return)
      ;+
      ?-  status.job
        %pending
          (thinking-indicator "Waiting for the assistant…")
        %working
          ?:  =(%edit mode.job)
            %-  thinking-indicator
            "Updating this card…"
          %-  thinking-indicator
          "Preparing an answer…"
        %answered
          ?:  =(%ask mode.job)
            ;div.ai-answer: {(trip response.job)}
          ;div
            ;div.ai-answer: {(trip response.job)}
            ;details.ai-revision
              ;summary: Review the edit
              ;div.ai-diff
                ;div.ai-version
                  ;p.diff-label: Before
                  ;p: {(trip title.job)}
                  ;p: {(trip (clean-body:effects front.job))}
                  ;p: {(trip (clean-body:effects back.job))}
                ==
                ;div.ai-version
                  ;p.diff-label: After
                  ;p: {(trip result-title.job)}
                  ;p: {(trip result-front.job)}
                  ;p: {(trip result-back.job)}
                ==
              ==
            ==
          ==
        %failed
          ;div
            ;details.technical
              ;summary: Error details
              ;p.readable-text: {(trip response.job)}
            ==
            ;p.muted: Check the request activity before trying again. A second request may incur another charge.
            ;div.item-actions
              ;form.inline
                =method   "post"
                =action   "/apps/seer/actions/retry-card-question"
                =hx-post  "/apps/seer/actions/retry-card-question"
                =hx-swap  "outerHTML"
                ;input(type "hidden", name "question-id", value question-tape);
                ;input(type "hidden", name "owner", value (scow %p owner.job));
                ;input(type "hidden", name "stack", value (tas-tape stack.job));
                ;input(type "hidden", name "return", value (trip return));
                ;button.secondary(type "submit"): Try again
              ==
              ;form.inline
                =method   "post"
                =action   "/apps/seer/actions/delete-card-question"
                =hx-post  "/apps/seer/actions/delete-card-question"
                =hx-swap  "outerHTML"
                ;input(type "hidden", name "question-id", value question-tape);
                ;input(type "hidden", name "owner", value (scow %p owner.job));
                ;input(type "hidden", name "stack", value (tas-tape stack.job));
                ;input(type "hidden", name "return", value (trip return));
                ;button.danger(type "submit"): Dismiss
              ==
            ==
          ==
      ==
      ;+  (packet-panel packet.job citations.job)
      ;+  (learning-panel [%stack owner.job stack.job `card.job] prompt.job provider.profile.job)
    ==
  ::
  ++  thinking-indicator
    |=  message=tape
    ^-  manx
    ;div.ai-waiting(role "status", aria-live "polite")
      ;span.thinking-dots(aria-hidden "true")
        ;span;
        ;span;
        ;span;
      ==
      ;span: {message}
    ==
  ::
  ++  ordered-contexts
    |=  matched=(list [@tas context-source])
    ^-  (list [@tas context-source])
    %+  sort  matched
    |=  [a=[@tas context-source] b=[@tas context-source]]
    ?:  =(created-at.+.a created-at.+.b)
      (gth -.a -.b)
    (gth created-at.+.a created-at.+.b)
  ::
  ++  contexts-waiting
    |=  rows=(list [@tas context-source])
    ^-  ?
    ?~  rows  %.n
    ?|  =(%pending status.+.i.rows)
        =(%working status.+.i.rows)
        $(rows t.rows)
    ==
  ::
  ++  context-kind-name
    |=  kind=context-kind
    ^-  tape
    ?-  kind
      %note  "note"
      %clay  "ship"
      %file  "file"
      %web   "web"
    ==
  ::
  ++  context-status-name
    |=  status=context-status
    ^-  tape
    ?-  status
      %pending  "Queued"
      %working  "Fetching source…"
      %ready    "Ready"
      %failed   "Needs attention"
    ==
  ::
  ++  role-name
    |=  role=omp-role
    ^-  tape
    ?-  role
      %smol     "Fast"
      %default  "Balanced"
      %slow     "Deep"
    ==
  ::
  ++  assistant-picker
    ^-  manx
    ;select(name "model", required "")
      ;*  ?.  ?=([[%toil *] ~] available-models)  ~
          :_  ~
          ;option(value "", selected "", disabled ""): Choose an assistant
      ;*  %+  turn  available-models
          |=  [model-id=@tas profile=assistant-model]
          ;option
            =value  (tas-tape model-id)
            =title  (trip description.profile)
            ;+  ;/  (model-option-label profile)
          ==
    ==
  ::
  ++  model-option-label
    |=  profile=assistant-model
    ^-  tape
    ?:  ?=(%toil provider.profile)  "Toil · saves chats, uses its own tools · no sources"
    =/  provider-name=tape
      ?-  provider.profile
        %codex   "Codex"
        %claude  "Claude Code"
      ==
    "{(role-name role.profile)} · {(trip label.profile)} · {provider-name}"
  ::
  ++  card-questions
    |=  [owner=@p stack-name=@tas item-name=@tas]
    ^-  (list [@tas card-question])
    %+  skim  ~(tap by questions)
    |=  [question-id=@tas job=card-question]
    ?&  =(owner owner.job)
        =(stack-name stack.job)
        =(item-name card.job)
    ==
  ::
  ++  questions-waiting
    |=  rows=(list [@tas card-question])
    ^-  ?
    ?~  rows  %.n
    ?|  =(%pending status.+.i.rows)
        =(%working status.+.i.rows)
        $(rows t.rows)
    ==
  ::
  ++  item-actions
    |=  [owner=@p stack-name=@tas item-name=@tas]
    ^-  manx
    ?.  =(owner our)
      ;div.hidden;
    ;div.item-actions
      ;+  ?~  available-models  ;span.hidden;
          ;button.secondary.assist-edit(type "button"): Edit with assistant
      ;form.inline
        =method   "post"
        =action   "/apps/seer/actions/raise-item"
        =hx-post  "/apps/seer/actions/raise-item"
        ;input(type "hidden", name "stack", value (tas-tape stack-name));
        ;input(type "hidden", name "item", value (tas-tape item-name));
        ;button.secondary(type "submit"): Review next
      ==
      ;form.inline(hx-confirm "Delete this card?")
        =method     "post"
        =action     "/apps/seer/actions/delete-item"
        =hx-post    "/apps/seer/actions/delete-item"
        ;input(type "hidden", name "stack", value (tas-tape stack-name));
        ;input(type "hidden", name "item", value (tas-tape item-name));
        ;button.danger(type "submit"): Delete
      ==
    ==
  ::
  ++  lookup-stack
    |=  [owner=@p name=@tas]
    ^-  (unit stack)
    ?:  =(owner our)
      (~(get by stacks) name)
    (~(get by subscriptions) [owner name])
  ::
  ++  stack-title
    |=  =stack
    ^-  tape
    ?.  ?=(%.y -.info.stack)
      (tas-tape name.stack)
    (trip title.p.info.stack)
  ::
  ++  tas-tape
    |=  value=@tas
    ^-  tape
    (trip value)
  ::
  ++  stack-url
    |=  [owner=@p name=@tas]
    ^-  tape
    "/apps/seer/stack/{(scow %p owner)}/{(tas-tape name)}"
  --
--
