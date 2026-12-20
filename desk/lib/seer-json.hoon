/-  *seer
/+  *seer, ev=seer-evidence
|%
++  primary-delta-to-json
  |=  del=primary-delta
  ^-  json
  =,  enjs:format
  %+  frond  -.del
  ?-  -.del
      %new-stack
    %-  pairs
    :~  term+s+term.del
    ==
      %add-item
    %+  frond  (scot %p who.del)
    %+  frond  stack.del
    (item-to-json data.del)
      %add-review-item
    %-  pairs
    :~  who+s+(scot %p who.del)
        stack+s+stack.del
        item+s+name.data.del
    ==
      %add-stack
    %+  frond  (scot %p who.del)
    %+  frond  name.data.del
    (total-build-to-json data.del)
      %delete-stack
    %-  pairs
    :~  who+s+(scot %p who.del)
        stack+s+stack.del
    ==
      %delete-item
    %-  pairs
    :~  who+s+(scot %p who.del)
        stack+s+stack.del
        item+s+item.del
    ==
      %delete-review-item
    %-  pairs
    :~  who+s+(scot %p who.del)
        stack+s+stack.del
        item+s+item.del
    ==
      %update-review
    :-  %a
    %+  turn
      ~(tap in +.del)
    review-to-json
      %update-stack
    %+  frond  (scot %p who.del)
    %+  frond  name.data.del
    (total-build-to-json data.del)
      %read
    %-  pairs
    :~  who+s+(scot %p who.del)
        stack+s+stack.del
        item+s+item.del
    ==
  ==
::
++  json-to-command
  |=  jon=json
  ^-  command
  ?>  ?=(%o -.jon)
  =/  version  (~(get by p.jon) 'schema_version')
  ~|  'unsupported-seer-schema'
  ?>  =(`(numb:enjs:format seer-schema-version) version)
  =/  epoch-text  (~(get by p.jon) 'idempotency_epoch')
  =/  operation-text  (~(get by p.jon) 'operation_id')
  ?>  ?=([~ %s *] epoch-text)
  ?>  ?=([~ %s *] operation-text)
  =/  epoch  (need (slaw %da p.u.epoch-text))
  ?>  =(p.u.epoch-text (scot %da epoch))
  =/  operation  p.u.operation-text
  ?>  ?&(!=('' operation) (bounded-text:ev operation 128))
  =/  payload  (~(get by p.jon) 'payload')
  ?>  ?=(^ payload)
  =/  result  (make-command epoch operation (json-to-action u.payload))
  =/  digest  (~(get by p.jon) 'payload_digest')
  ?~  digest  result
  ?>  ?=(%s -.u.digest)
  ?>  =((need (slaw %ux p.u.digest)) digest.result)
  result
::
++  json-to-action
  |=  jon=json
  =,  dejs:format
  %-  action
  =<  (seer-action jon)
  |%
  ++  seer-action
    %-  of
    :~  new-stack+new-stack
        new-item+new-item
    ::
        delete-stack+delete-stack
        delete-item+delete-item
    ::
        edit-stack+edit-stack
        edit-item+edit-item
    ::
        schedule-item+schedule-item
        raise-item+raise-item
        answered-item+answered-item
        review-stack+review-stack
    ::
        subscribe+subscribe
        unsubscribe+unsubscribe
    ::
        read+read
        update-review+update-review
    ==
  ::
  ++  new-stack
    %-  ot
    :~  name+so
        title+so
        items+item
    ==
  ::
  ::  Older clients omit the sigil on these fields.
  ++  ship-name  (su ;~(pfix (punt sig) fed:ag))
  ::
  ++  new-item
    %-  ot
    :~  stack-owner+(su ;~(pfix sig fed:ag))
        who+ship-name
        stak+so
        name+so
        title+so
        perm+perm-config
        front+so
        back+so
    ==
  ::
  ++  schedule-item
    %-  ot
    :~  stak+so
        item+so
        scheduled+di
    ==
  ::
  ++  raise-item
    %-  ot
    :~  who+ship-name
        stak+so
        item+so
    ==
  ::
  ++  review-stack
    %-  ot
    :~  who+(su ;~(pfix sig fed:ag))
        stak+so
    ==
  ::
  ++  answered-item
    %-  ot
    :~  owner+(su ;~(pfix sig fed:ag))
        stak+so
        item+so
        answer+recall-grade
    ==
  ::
  ++  delete-stack
    %-  ot
    :~  who+(su ;~(pfix sig fed:ag))
        stak+so
    ==
  ::
  ++  delete-item
    %-  ot
    :~  stak+so
        item+so
    ==
  ::
  ++  edit-stack
    %-  ot
    :~  name+so
        title+so
    ==
  ::
  ++  edit-item
    %-  ot
    :~  who+ship-name
        stak+so
        name+so
        title+so
        perm+perm-config
        front+so
        back+so
    ==
  ::
  ++  recall-grade
    %-  su
    ;~  pose
      (jest %again)
      (jest %hard)
      (jest %good)
      (jest %easy)
    ==
  ::
  ++  perm-config
    %-  ot
    :~  :-  %read
        %-  ot
        :~  mod+(su ;~(pose (jest %black) (jest %white)))
            who+whoms
        ==
        :-  %write
        %-  ot
        :~  mod+(su ;~(pose (jest %black) (jest %white)))
            who+whoms
        ==
    ==
  ::
  ++  item
    |=  jon=json
    ~!  jon+jon
    ?~  jon
      ~
    ((om same) jon)
  ::
  ++  update-review
    |=  jon=json
    ?~  jon
      ~
    ((om same) jon)
  ::
  ++  whoms
    |=  jon=json
    ^-  (set whom:clay)
    =/  x  ((ar ship-name) jon)
    %-  (set whom:clay)
    %-  ~(run in (sy x))
    |=(w=@ [& w])
  ::
  ++  subscribe
    %-  ot
    :~  who+(su fed:ag)
        stak+so
    ==
  ::
  ++  unsubscribe
    %-  ot
    :~  who+(su fed:ag)
        stak+so
    ==
  ::
  ++  read
    %-  ot
    :~  who+(su fed:ag)
        stak+so
        item+so
    ==
  ::
  --
::
::  The unsigned Unix millisecond encoder cannot represent earlier
::  dates. Return null for that field, as bounded reads do.
::
++  date-json
  |=  date=@da
  ^-  json
  ?:  (lth date ~1970.1.1)  ~
  (time:enjs:format date)
::
++  stack-info-to-json
  |=  con=stack-info
  ^-  json
  %-  pairs:enjs:format
  :~  :-  %owner          [%s (scot %p owner.con)]
      :-  %title          [%s title.con]
      :-  %allow-edit     [%s allow-edit.con]
      :-  %date-created   (date-json date-created.con)
      :-  %last-modified  (date-json last-modified.con)
      :-  %filename       [%s filename.con]
  ==
::
++  tang-to-json
  |=  tan=tang
  %-  wall:enjs:format
  %-  zing
  %+  turn  tan
  |=  a=tank
  (wash [0 80] a)
::
++  string-to-symbol
  |=  tap=tape
  ^-  @tas
  %-  crip
  %+  turn  tap
  |=  a=@
  ?:  ?|  &((gte a 'a') (lte a 'z'))
          &((gte a '0') (lte a '9'))
      ==
    a
  ?:  &((gte a 'A') (lte a 'Z'))
    (add 32 a)
  '-'
::
++  item-to-json
  |=  =item
  ^-  json
  %-  pairs:enjs:format
  :~  content+(content-full-json name.item content.item)
      learn+(status-to-json learn.item)
      last-review+(maybe last-review.item date-json)
      name+s+name.item
  ==
::
++  stack-build-to-json
  |=  bud=(each stack-info tang)
  ^-  json
  ?:  ?=(%.y -.bud)
    (stack-info-to-json +.bud)
  (tang-to-json +.bud)
::
++  status-to-json
  |=  status=learn
  ^-  json
  %-  pairs:enjs:format
  :~  :-  %ease  [%s (scot %rs ease.status)]
      :-  %interval  [%s (scot %dr interval.status)]
      :-  %box  [%s (scot %u box.status)]
  ==
::
++  stack-status-to-json
  |=  stack=stack
  ^-  json
  :-  %o
  %+  roll  ~(tap in ~(key by items.stack))
  |=  [item-name=@tas out=(map @t json)]
  =/  =item  (~(got by items.stack) item-name)
  %+  ~(put by out)
    item-name
  (status-to-json learn.item)
::
++  total-build-to-json
  |=  stack=stack
  ^-  json
  ::  Keep the bare ship spelling on the wire, but give native JSON
  ::  readers strings, not prequoted tokens tagged as numbers.
  =/  members
    |=  ships=(set @p)
    ^-  json
    :-  %a
    %+  turn  ~(tap in ships)
    |=  who=@p
    [%s (rsh [3 1] (scot %p who))]
  %-  pairs:enjs:format
  :~  info+(stack-build-to-json info.stack)
      ::
      :+  %review-items  %o
      %+  roll  ~(tap in ~(key by review-items.stack))
      |=  [item=@tas out=(map @t json)]
      =/  item-build  (~(got by review-items.stack) item)
      %+  ~(put by out)  item
      (item-to-json item-build)
      :+  %items  %o
      %+  roll  ~(tap in ~(key by items.stack))
      |=  [item=@tas out=(map @t json)]
      =/  item-build  (~(got by items.stack) item)
      %+  ~(put by out)  item
      (item-to-json item-build)
      ::
      :-  %contributors
      %-  pairs:enjs:format
      :~  mod+s+mod.contributors.stack
          who+(members who.contributors.stack)
      ==
      ::
      subscribers+(members subscribers.stack)
      ::
      [%last-update (date-json last-update.stack)]
  ==
::
++  review-to-json
  |=  =review
  ^-  json
  %-  pairs:enjs:format
  :~  who+s+(scot %p who.review)
      stack+s+stack.review
      item+s+item.review
  ==
::
++  content-full-json
  |=  [content-name=@tas =content]
  ^-  json
  =,  enjs:format
  %-  pairs
  :~  note-id+s+content-name
      author+s+(scot %p author.content)
      title+s+title.content
      date-created+(date-json date-created.content)
      snippet+s+snippet.content
      front+s+front.content
      back+s+back.content
      num-comments+(numb ~(wyt by comments.content))
      comments+(comments-page comments.content 0 50)
      read+b+read.content
      pending+b+pending.content
  ==
::
++  comments-page
  |=  [comments=(map @da comment) start=@ud end=@ud]
  ^-  json
  =/  coms=(list [@da comment])
    %+  sort  ~(tap by comments)
    |=  [[d1=@da comment] [d2=@da comment]]
    (gte d1 d2)
  %-  comments-list-json
  (scag end (slag start coms))
::
++  comments-list-json
  |=  comments=(list [@da comment])
  ^-  json
  =,  enjs:format
  :-  %a
  (turn comments comment-json)
::
++  comment-json
  |=  [date=@da com=comment]
  ^-  json
  =,  enjs:format
  %+  frond:enjs:format
    (scot %da date)
  %-  pairs
  :~  author+s+(scot %p author.com)
      date-created+(date-json date-created.com)
      content+s+content.com
      pending+b+pending.com
  ==
::
++  maybe
  |*  [unit=(unit) enjs=$-(* json)]
  ^-  json
  ?~  unit  ~
  (enjs u.unit)
--
