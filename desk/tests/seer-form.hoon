::  tests for /lib/seer-form: the fields it reads from a body are the
::  ones +yquy:de-purl:html parses, for plain bodies and for every body
::  that parser refuses.
::
/+  *test, form=seer-form
|%
::  +parsed: what the agent took from a body before /lib/seer-form
::
++  parsed
  |=  body=@t
  ^-  (list [p=@t q=@t])
  (fall (rush body yquy:de-purl:html) ~)
::  +differing: the bodies +pairs:form reads differently from the parser
::
++  differing
  |=  bodies=(list @t)
  ^-  (list @t)
  (skip bodies |=(body=@t =((pairs:form body) (parsed body))))
::  +bytes: a body from its bytes, a NUL among them kept
::
++  bytes
  |=  raw=(list @)
  ^-  @t
  (rep 3 raw)
::
++  test-plain-fields
  ^-  tang
  ;:  weld
    %+  expect-eq
      !>  `(list [@t @t])`~[['name' 'deck'] ['title' 'A deck']]
      !>  (pairs:form 'name=deck&title=A+deck')
    %+  expect-eq
      !>  `(list [@t @t])`~[['a' '{"k":[1,2]}'] ['b' ''] ['c' ''] ['a' 'again']]
      !>  (pairs:form 'a=%7B%22k%22%3A%5B1%2C2%5d%7d;b=&c&a=again')
    %+  expect-eq
      !>  `(list [@t @t])`~[['~zod/s1' '!*\'()-_.~:,/?'] ['k y' 'é']]
      !>  (pairs:form '~zod/s1=!*\'()-_.~:,/?&k+y=%C3%A9')
    ::  a decoded NUL leaves no byte in a cord, as in the parser
    ::
    %+  expect-eq
      !>  `(list [@t @t])`~[['ab' 'cd']]
      !>  (pairs:form 'a%00b=c%00d')
  ==
::
++  test-bodies-the-parser-refuses
  ^-  tang
  =/  bodies=(list @t)
    :~  ''  '='  '=1'  'a=1&'  'a=1&&b=2'  '&a=1'  'a=1;'  'a==1'  'a=1=2'
        'a=%'  'a=%4'  'a=%4g'  'a=%g4'  'a%=1'  'a b=1'  'a="1"'  'a=1#top'
        'a=[1]'  'a=1\0a'  'a=é'
    ==
  ;:  weld
    (expect-eq !>(~) !>((differing bodies)))
    (expect-eq !>(~) !>((skip bodies |=(body=@t =(~ (pairs:form body))))))
  ==
::  every byte as a character of a key, of a value, and alone
::
++  test-every-byte
  ^-  tang
  =/  bodies=(list @t)
    %-  zing
    %+  turn  (gulf 0 255)
    |=  c=@
    ^-  (list @t)
    :~  (bytes ~[c])
        (bytes ~['k' c '=' 'v'])
        (bytes ~[c 'k' '=' 'v'])
        (bytes ~['k' '=' 'v' c])
        (bytes ~['k' '=' c 'v' '&' 'l' '=' c 'w'])
    ==
  (expect-eq !>(~) !>((differing bodies)))
::  every byte as either digit of an escape, and every escape of two
::  hex digits
::
++  test-every-escape
  ^-  tang
  =/  digits=(list @)  "0123456789abcdefABCDEF"
  =/  bodies=(list @t)
    %-  zing
    ^-  (list (list @t))
    :~  (turn (gulf 0 255) |=(c=@ (bytes ~['k' '=' 'a' '%' c '1' 'b'])))
        (turn (gulf 0 255) |=(c=@ (bytes ~['k' '=' 'a' '%' '4' c 'b'])))
        (turn (gulf 0 255) |=(c=@ (bytes ~['k' '%' c])))
        %-  zing
        %+  turn  digits
        |=  hi=@
        ^-  (list @t)
        (turn digits |=(lo=@ (bytes ~['%' hi lo '=' '%' hi lo '%' lo hi])))
    ==
  (expect-eq !>(~) !>((differing bodies)))
::  bodies of up to 23 characters drawn from the ones the grammar turns on
::
++  test-drawn-bodies
  ^-  tang
  =/  alphabet=(list @)  "ab=&;%+2Fc0 ~/?:,#'\"g"
  =/  size  (lent alphabet)
  =/  rng  ~(. og 0x5eed)
  =|  bodies=(list @t)
  =/  left  4.000
  |-
  ?.  =(0 left)
    =^  length  rng  (rads:rng 24)
    =|  body=(list @)
    |-
    ?:  =(0 length)  ^$(left (dec left), bodies [(bytes body) bodies])
    =^  at  rng  (rads:rng size)
    $(length (dec length), body [(snag at alphabet) body])
  ;:  weld
    (expect-eq !>(~) !>((differing bodies)))
    ::  the draw reaches both outcomes
    ::
    (expect-eq !>(%.y) !>((lien bodies |=(body=@t ?=(^ (parsed body))))))
    (expect-eq !>(%.y) !>((lien bodies |=(body=@t &(!=('' body) ?=(~ (parsed body)))))))
  ==
--
