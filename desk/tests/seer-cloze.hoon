::  Cloze deletions: the parser, and what the review page sends before
::  and after the learner asks for the answer.
/-  *seer
/+  *test, cloze=seer-cloze, effects=seer-effects
/=  sim  /tests/seer
|%
++  check
  |=  [raw=@t hidden=tape shown=tape]
  ^-  tang
  =/  got  (parse:cloze raw)
  (expect-eq !>([%.y hidden shown]) !>(got))
++  unchanged
  |=  raw=@t
  ^-  tang
  (expect-eq !>([%.n (trip raw) (trip raw)]) !>((parse:cloze raw)))
++  test-simple
  (check 'A {{c1::word}}.' "A [...]." "A word.")
++  test-hint
  (check '{{c1::Paris::city}}' "[city]" "Paris")
++  test-start-end-and-adjacent
  (check '{{c0::a}}{{c1::b}} or {{c123::c::letter}}' "[...][...] or [letter]" "ab or c")
++  test-unicode
  (check '東京 {{c2::سلام::عربي}} 🌲' "東京 [عربي] 🌲" "東京 سلام 🌲")
++  test-unclosed  (unchanged 'x {{c1::')
++  test-empty  (unchanged '{{c1::}} and {{c1::::hint}}')
++  test-other  (unchanged '{{x}}')
++  test-number  (unchanged '{{c::word}} {{ca::bad}}')
++  test-plain  (unchanged 'Just text. 🌲')
++  test-recovery
  (check '{{c1::unfinished {{c3::ok}}' "\7b\7bc1::unfinished [...]" "\7b\7bc1::unfinished ok")
++  make
  |=  front=@t
  =/  parent  (do:sim ag:sim [%new-stack %s1 'Stack' ~])
  (do:sim parent [%new-item ~zod ~zod %s1 %quasar-id 'QuasarXYZ' *perm-config front 'BackXYZ QuasarXYZ'])
++  contains
  |=  [html=tape needle=tape yes=?]
  ^-  tang
  ?:  =(yes ?=(^ (find needle html)))  ~
  [leaf+"Expected presence {<yes>}: {needle}" ~]
++  test-review-html
  ^-  tang
  =/  raw  '{{c1::QuasarXYZ}} and {{c12::NebulaXYZ::sky}}'
  =/  core  (make raw)
  =/  initial  (saved:sim core)
  =/  first  (show:sim core)
  =/  before  (trip q:(need data.-.first))
  =/  prefix  "/apps/seer/review/reveal?head="
  =/  start  (find prefix before)
  ?~  start  [leaf+"No reveal URL" ~]
  =/  rest  (slag u.start before)
  =/  url  (crip (scag (need (find "\"" rest)) rest))
  =/  second  (send:sim +.first owner:sim %'GET' url ~ ~)
  =/  after  (trip q:(need data.-.second))
  =/  st  (saved:sim +.second)
  =/  stk  (~(got by stacks.st) %s1)
  =/  card  (~(got by items.stk) %quasar-id)
  ;:  weld
    (contains before "class=\"review-prompt\" dir=\"auto\">[...] and [sky]" %.y)
    (contains before "QuasarXYZ" %.n)
    (contains before "NebulaXYZ" %.n)
    (contains before "BackXYZ" %.n)
    (contains before "quasar-id" %.n)
    (contains after "class=\"review-prompt\" dir=\"auto\">QuasarXYZ and NebulaXYZ" %.y)
    (contains after "BackXYZ QuasarXYZ" %.y)
    (contains after "[...] and [sky]" %.n)
    (contains after "name=\"head-revision\"" %.y)
    (expect-eq !>(raw) !>((clean-body:effects front.content.card)))
    (expect-eq !>(stacks.initial) !>(stacks.st))
    (expect-eq !>(1) !>(~(wyt by review-items.stk)))
  ==
::  An assistant action from the revealed card must come back to it, not to
::  the masked one; an unreadable revision never reaches the push header.
++  test-question-keeps-the-reveal
  ^-  tang
  =/  core  (make 'A {{c1::NebulaXYZ}}')
  =/  first  (show:sim core)
  =/  before  (trip q:(need data.-.first))
  =/  prefix  "/apps/seer/review/reveal?head="
  =/  rest  (slag (add (need (find prefix before)) (lent prefix)) before)
  =/  revision  (crip (scag (need (find "\"" rest)) rest))
  =/  delete
    |=  return=@t
    ^-  simple-payload:http
    =/  body
      %+  rap  3
      :~  'operation-id=op1&idempotency-epoch='  (scot %da epoch.operating:(saved:sim core))
          '&question-id=q1&owner=~zod&stack=s1&item=quasar-id&return='  return
      ==
    -:(send:sim +.first owner:sim %'POST' '/apps/seer/actions/delete-card-question' ~ `(as-octs:mimes:html body))
  =/  pushed
    |=  payload=simple-payload:http
    ^-  (unit @t)
    =/  heads  headers.response-header.payload
    |-  ^-  (unit @t)
    ?~  heads  ~
    ?:  =('HX-Push-Url' key.i.heads)  `value.i.heads
    $(heads t.heads)
  =/  kept  (delete (cat 3 'review%2F' revision))
  =/  bad  (delete 'review%2F0v1%0Ax')
  ;:  weld
    (expect-eq !>(`(cat 3 '/apps/seer/review/reveal?head=' revision)) !>((pushed kept)))
    (contains (trip q:(need data.kept)) "NebulaXYZ" %.y)
    (expect-eq !>(``@t`'/apps/seer/review') !>((pushed bad)))
    (contains (trip q:(need data.bad)) "NebulaXYZ" %.n)
  ==
++  test-review-ordinary
  ^-  tang
  =/  page  -:(show:sim (make 'OrdinaryXYZ'))
  =/  html  (trip q:(need data.page))
  ;:  weld
    (contains html "OrdinaryXYZ" %.y)
    (contains html "<details class=\"flip\"" %.y)
    (contains html "BackXYZ" %.y)
    (contains html "/apps/seer/review/reveal?head=" %.n)
  ==
--
