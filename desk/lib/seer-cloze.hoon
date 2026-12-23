::  Scan ASCII delimiters on a tape. Never convert the index to a number.
|%
++  deletion
  |=  src=tape
  ^-  (unit [answer=tape hint=tape rest=tape])
  ?.  ?=([%123 %123 %'c' @ *] src)  ~
  =/  digits  t.t.t.src
  ?.  &((gte i.digits '0') (lte i.digits '9'))  ~
  =/  tail=tape  t.digits
  |-
  ?~  tail  ~
  ?:  &((gte i.tail '0') (lte i.tail '9'))
    $(tail t.tail)
  ?.  ?=([%':' %':' *] tail)  ~
  =/  body  t.t.tail
  =|  acc=tape
  =|  answer=(unit tape)
  |-
  ?~  body  ~
  ::  Do not consume the start of a later deletion in an unclosed one.
  ?:  ?=([%123 %123 *] body)  ~
  ?:  ?=([%125 %125 *] body)
    ?~  acc  ~
    ?~  answer
      `[(flop acc) ~ t.t.body]
    `[u.answer (flop acc) t.t.body]
  ?:  ?=([%':' %':' *] body)
    ?:  |(?=(~ acc) ?=(^ answer))  ~
    $(body t.t.body, answer `(flop acc), acc ~)
  $(body t.body, acc [i.body acc])
::  Return both views in one pass. The flag selects server-side reveal.
++  parse
  |=  raw=@t
  ^-  [found=? prompt=tape filled=tape]
  =/  src  (trip raw)
  ?~  (find "\7b\7bc" src)  [%.n src src]
  =|  out=[found=? prompt=tape filled=tape]
  =.  found.out  %.n
  |-
  ?~  src  [found.out (flop prompt.out) (flop filled.out)]
  =/  hit  (deletion src)
  ?~  hit
    $(src t.src, prompt.out [i.src prompt.out], filled.out [i.src filled.out])
  =/  label  ?~(hint.u.hit "[...]" "[{hint.u.hit}]")
  %=  $
    src         rest.u.hit
    found.out   %.y
    prompt.out  (weld (flop label) prompt.out)
    filled.out  (weld (flop answer.u.hit) filled.out)
  ==
--
