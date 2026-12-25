::  the fields of a posted form, for /app/seer. everything here is pure.
::
=>  |%
    ::  +digit-bytes: a byte for each character: .scale times its value
    ::  as a hex digit of either case, 255 for any other
    ::
    ++  digit-bytes
      |=  scale=@
      ^-  @
      %+  roll  (gulf 0 255)
      |=  [c=@ bytes=@]
      %+  con  bytes
      %+  lsh  [3 c]
      ?:  &((gte c '0') (lte c '9'))  (mul scale (sub c '0'))
      ?:  &((gte c 'A') (lte c 'F'))  (mul scale (sub c 55))
      ?:  &((gte c 'a') (lte c 'f'))  (mul scale (sub c 87))
      255
    --
|%
::  +pairs: the fields of an application/x-www-form-urlencoded body, in
::  order, as +yquy:de-purl:html parses them; ~ for a body that parser
::  does not take whole. that parser runs a rule for every character,
::  and the loader's scores for two thousand cards are a 200 kB body.
::  a body of plain fields is read here in one pass, a step for each
::  character; any other body goes to the parser, so the parser's
::  answer stands for every body.
::
++  pairs
  |=  body=@t
  ^-  (list [p=@t q=@t])
  =/  quick  (plain-pairs (trip body))
  ?^  quick  u.quick
  (fall (rush body yquy:de-purl:html) ~)
::  +plain-pairs: the bytes .raw as fields joined by & or ; where each
::  is a key of one character or more, then = and a value or neither.
::  ~ for a body of any other shape, or one with a character the
::  parser's +pquo does not take.
::
++  plain-pairs
  |=  raw=tape
  ^-  (unit (list [p=@t q=@t]))
  ::  .run is the decoded key or value so far, newest character first;
  ::  .key is the key of the pair whose value .run is
  ::
  =|  [out=(list [p=@t q=@t]) key=(unit @t) run=tape]
  ::  no step here can crash: skip the trace hint each would push
  ::
  !.
  |-  ^-  (unit (list [p=@t q=@t]))
  ?~  raw
    ?~  key
      ?~  run  ~
      `(flop [[(crip (flop run)) ''] out])
    `(flop [[u.key (crip (flop run))] out])
  =/  c=@  i.raw
  ?:  =('%' c)
    ?.  ?=([@ @ *] t.raw)  ~
    =/  high  (cut 3 [`@`i.t.raw 1] high-digits)
    =/  low  (cut 3 [`@`i.t.t.raw 1] low-digits)
    ?:  |(=(255 high) =(255 low))  ~
    $(raw t.t.t.raw, run [`@tD`(add high low) run])
  ?:  =(1 (cut 0 [c 1] plain))
    $(raw t.raw, run [i.raw run])
  ?:  =('+' c)
    $(raw t.raw, run [' ' run])
  ?:  =('=' c)
    ?:  |(?=(^ key) ?=(~ run))  ~
    $(raw t.raw, key `(crip (flop run)), run ~)
  ?.  |(=('&' c) =(';' c))  ~
  ?~  key
    ?~  run  ~
    $(raw t.raw, out [[(crip (flop run)) ''] out], run ~)
  $(raw t.raw, out [[u.key (crip (flop run))] out], key ~, run ~)
::  +plain: a bit for each character a field holds as itself: +pure,
::  and / ? : , which +pquo adds
::
++  plain
  ^~
  %+  roll
    (trip 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.!~*\'()/?:,')
  |=([c=@ bits=@] (con bits (bex c)))
::  the two hex digits of an escape add up to its byte
::
++  high-digits  ^~((digit-bytes 16))
++  low-digits  ^~((digit-bytes 1))
--
