::  /hoon/info/seer/mar
::
/-  seer
!:
|_  stak=stack-info:seer
::
++  grow
  |%
  ++  mime
    :-  /text/x-seer-info
    (as-octs:mimes:html (of-wain:format txt))
  ++  txt
    ^-  wain
    :~  (cat 3 'owner: ' (scot %p owner.stak))
        (cat 3 'title: ' title.stak)
        (cat 3 'filename: ' filename.stak)
        (cat 3 'allow-edit: ' allow-edit.stak)
        (cat 3 'date-created: ' (scot %da date-created.stak))
        (cat 3 'last-modified: ' (scot %da last-modified.stak))
    ==
  --
++  grab
  |%
  ++  mime
    |=  [=mite len=@ tex=@]
    ::  The final date ends in a digit, never a zero octet.
    ?>  =(len (met 3 tex))
    ::  Only the title can span lines. Its text may itself include a
    ::  filename line, so locate the start of the footer from the end.
    =/  raw  (trip tex)
    =/  owner-end  (need (find "\0a" raw))
    =/  marker  "\0afilename: "
    =/  after  (need (find (flop marker) (flop raw)))
    =/  title-end  (sub len (add after (lent marker)))
    =/  owner  (end [3 owner-end] tex)
    =/  title  (rsh [3 +(owner-end)] (end [3 title-end] tex))
    (txt [owner title (to-wain:format (rsh [3 +(title-end)] tex))])
  ++  txt
    |=  txs=(pole @t)
    ^-  stack-info:seer
    ?>  ?=  $:  owner=@t
                title=@t
                filename=@t
                allow-edit=@t
                date-created=@t
                last-modified=@t
                *
             ==
           txs
    ::  Keep the title bytes intact; crip drops embedded NULs.
    =/  prefix  'title: '
    =/  size  (met 3 prefix)
    ?>  =(prefix (end [3 size] title.txs))
    =/  timestamp
      |=  [label=@t line=@t]
      ^-  @da
      =/  parts=date  (rash line ;~(pfix (jest label) when:so))
      =/  stamp  (year parts)
      ::  year carries excess days and clock units. Ignore only fraction padding.
      =/  actual  (yore stamp)
      ?>  =(t.parts(f ~) t.actual(f ~))
      stamp
    ::
    :*  %+  rash  owner.txs
        ;~(pfix (jest 'owner: ~') fed:ag)
    ::
        (rsh [3 size] title.txs)
    ::
        %+  rash  filename.txs
        ;~(pfix (jest 'filename: ') (cook crip (star next)))
    ::
      %+  rash  allow-edit.txs
      ;~  pfix
        (jest 'allow-edit: ')
        %+  cook  edit-config:seer
        ;~(pose (jest %item) (jest %all) (jest %none))
      ==
    ::
      (timestamp 'date-created: ~' date-created.txs)
      (timestamp 'last-modified: ~' last-modified.txs)
    ==
  ++  noun  stack-info:seer
  --
++  grad  %mime
--
