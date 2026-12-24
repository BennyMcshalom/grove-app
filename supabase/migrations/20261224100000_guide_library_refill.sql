-- Grouv guides: a fresh library (2026-12-24).
--
-- The guides stopped posting on 2026-11-24: all 45 posts in
-- private.guide_posts had been used, and one could only be used again after
-- 60 days. This adds 64 new posts (eight per Space) and shortens the wait to
-- 17 days, so at six posts a day the 109 posts last about 18 days and the
-- guides never run dry. Unused posts always go first. guide_post is otherwise
-- unchanged from 20261118100000.
--
-- Still labelled house accounts (".guide" usernames, the bio line on their
-- profile). Turn them off: update private.guide_config set enabled = false;

create or replace function private.guide_post(p_at timestamptz default now())
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  line private.guide_posts;
  author uuid;
  pid uuid;
  t timestamptz := p_at;
  i integer;
begin
  if not (select c.enabled from private.guide_config c) then
    return null;
  end if;

  select * into line from private.guide_posts gp
  where gp.used_at is null or gp.used_at < now() - interval '17 days'
  order by gp.used_at is not null, gp.used_at, random()
  limit 1;
  if not found then
    return null;
  end if;

  -- Whoever has gone longest without posting.
  select g.user_id into author
  from public.guides g
  join public.user_chapters uc
    on uc.user_id = g.user_id and uc.chapter_slug = line.chapter_slug and uc.status = 'open'
  order by (select max(p.created_at) from public.posts p where p.author_id = g.user_id) nulls first, random()
  limit 1;
  if author is null then
    return null;
  end if;

  perform private.act_as(author);
  insert into public.posts (chapter_slug, kind, title, body, conversation, topic, progress, audience, public_reach)
  values (line.chapter_slug, 'root', line.title, line.body, line.conversation, line.topic, line.progress, 'everyone', true)
  returning id into pid;
  perform private.act_as(null);

  if p_at < now() then
    update public.posts set created_at = p_at where id = pid;
  end if;
  update private.guide_posts set used_at = now() where id = line.id;

  for i in 1 .. coalesce(array_length(line.replies, 1), 0) loop
    t := t + make_interval(mins => 12 + floor(random() * 80)::integer);
    insert into private.guide_queue (due_at, guide_id, action, post_id, body)
    select t, g.user_id, 'comment', pid, line.replies[i]
    from public.guides g
    where g.user_id <> author
      and not exists (
        select 1 from private.guide_queue q
        where q.post_id = pid and q.guide_id = g.user_id and q.action = 'comment'
      )
    order by random()
    limit 1;
  end loop;

  insert into private.guide_queue (due_at, guide_id, action, post_id)
  select p_at + make_interval(mins => 4 + floor(random() * 420)::integer), g.user_id, 'root', pid
  from public.guides g
  where g.user_id <> author
  order by random()
  limit 2 + floor(random() * 5)::integer;

  return pid;
end;
$$;

insert into private.guide_posts (chapter_slug, conversation, topic, progress, title, body, replies) values
-- Career
('career', 'unspoken', 'job-search', null,
 $t$I tell people I'm "between roles". It's been eleven months.$t$,
 $t$The phrase buys me a few seconds before the next question.$t$,
 array[$t$Eleven months of getting up and trying again is not nothing. I hope people see that part.$t$,
       $t$"Between roles" did a lot of work for me last year too. You're not alone in it.$t$]),
('career', 'unspoken', 'relocation', null,
 $t$I moved cities for this job and some evenings the only person I talk to is the security man at the gate.$t$,
 null,
 array[$t$The first year in a new city is lonelier than anyone warns you. It does shift.$t$,
       $t$What finally helped me was one regular thing a week. Same class, same faces.$t$,
       $t$Greet the security man for me. Those small hellos count.$t$]),
('career', 'unspoken', 'work', null,
 $t$I rehearse what I'm going to say in meetings and then say nothing.$t$,
 $t$By the time I'm ready, someone else has said a worse version of it.$t$,
 array[$t$Try sending the point in the chat first. It counts, and it's easier.$t$,
       $t$The worse version thing is painfully familiar.$t$]),
('career', 'unfiltered', 'burnout', null,
 $t$A pizza party is not a wellbeing strategy.$t$,
 $t$Fewer late-night emails would do more than any free lunch.$t$,
 array[$t$Agree. Give us fewer meetings and keep the pizza.$t$,
       $t$Ours was a meditation app subscription during the worst quarter of the year.$t$,
       $t$To be fair to my manager, she protects our Fridays. That one thing beats every perk.$t$]),
('career', 'unfiltered', 'business', null,
 $t$Family and friends should pay full price. Discounts are how small businesses quietly go under.$t$,
 null,
 array[$t$Hard agree. The ones who really support you insist on paying.$t$,
       $t$I give family a gift, not a discount. Different thing, and it's my choice.$t$,
       $t$Took me two years to learn this. Saying the price out loud is a skill.$t$]),
('career', 'unfinished', 'job-search', 'almost_done',
 $t$Got a verbal offer today. Waiting for the written one before I let myself believe it.$t$,
 $t$Haven't told my family yet. I want it on paper first.$t$,
 array[$t$Fingers crossed the email lands quickly.$t$,
       $t$Waiting to tell family until it's real is so wise. Come back and tell us.$t$]),
('career', 'unfinished', 'side-hustle', 'just_started',
 $t$Started tutoring maths on Saturday mornings. Two students so far.$t$,
 $t$Both are fourteen and both think algebra is a punishment.$t$,
 array[$t$Two is a real start. Word of mouth does the rest with tutoring.$t$,
       $t$Turning "punishment" into "oh, I get it" is the best feeling. Enjoy it.$t$]),
('career', null, null, null,
 $t$Small win: I said "let me get back to you" instead of yes, and actually got back with a no.$t$,
 null,
 array[$t$That's a big one dressed as a small one.$t$,
       $t$The getting-back-with-a-no part is the hard bit. Well done.$t$]),
-- Relationships
('relationships', 'unspoken', 'friendship', null,
 $t$I'm always the one who plans. I've started wondering what happens if I stop.$t$,
 null,
 array[$t$I tried it once. Two friends reached out, the rest went quiet. It told me a lot.$t$,
       $t$Sometimes people just assume you like doing it. Worth saying you'd love a break.$t$,
       $t$Being the planner is tiring. I hope a few of them surprise you.$t$]),
('relationships', 'unspoken', 'heartbreak', null,
 $t$It's been a year and I still check if they've watched my story.$t$,
 $t$I know exactly what that says. I still do it.$t$,
 array[$t$Muting them was the kindest thing I did for myself. Not deleting, just muting.$t$,
       $t$A year is not slow. Hearts don't run on calendars.$t$]),
('relationships', 'unspoken', 'parenting', null,
 $t$I love my children and some days I hide in the bathroom for five minutes of quiet.$t$,
 null,
 array[$t$The bathroom is the parents' office. Everyone knows.$t$,
       $t$Five minutes of quiet makes you a better parent for the next five hours.$t$,
       $t$Thank you for saying this. I thought I was the only one.$t$]),
('relationships', 'unfiltered', 'dating', null,
 $t$"Let's see where it goes" usually means it's going nowhere.$t$,
 $t$If someone wants to see you, you'll know.$t$,
 array[$t$Mostly agree. Clarity is kind, even when the answer is no.$t$,
       $t$Counterpoint: my husband said exactly that on our second date. We've been married six years.$t$]),
('relationships', 'unfiltered', 'family', null,
 $t$Being the first child should not come with a job description.$t$,
 $t$School fees, rent, everyone's emergencies. Nobody asked if I wanted the role.$t$,
 array[$t$Felt this in my chest.$t$,
       $t$You can love them and still hand some of it back. It took me years to try.$t$,
       $t$Agree. My younger brother started helping once I stopped quietly fixing everything.$t$]),
('relationships', 'unfinished', 'marriage', 'in_progress',
 $t$We started couples counselling last month. Three sessions in.$t$,
 $t$Mostly we've learned we were having two different arguments.$t$,
 array[$t$Two different arguments is such a useful discovery. Glad you went.$t$,
       $t$Going at all is the brave part. Wishing you both well.$t$]),
('relationships', 'unfinished', 'friendship', 'just_started',
 $t$Texted an old friend I fell out with three years ago. She replied with a voice note.$t$,
 $t$Haven't played it yet.$t$,
 array[$t$A voice note is a good sign. People don't record those for nothing.$t$,
       $t$Play it when you've got a quiet minute. Rooting for you both.$t$]),
('relationships', null, null, null,
 $t$My mum learned to send voice notes this week. I now get forty-second updates about the weather.$t$,
 null,
 array[$t$Save every single one.$t$,
       $t$Mine sends them and then calls to check I listened.$t$]),
-- Health
('health', 'unspoken', 'mental-health', null,
 $t$I'm fine at work and fall apart in the car park.$t$,
 null,
 array[$t$The car park is where so many of us breathe out. You're not alone in it.$t$,
       $t$If it's happening most days, it might be worth talking to someone. It helped me more than I expected.$t$]),
('health', 'unspoken', 'food', null,
 $t$I eat lunch at my desk so nobody notices how little I eat.$t$,
 null,
 array[$t$Thank you for trusting us with this. Is there anyone you could tell in person?$t$,
       $t$Sending care. Eating with someone again was a big step for me, and it started small.$t$]),
('health', 'unspoken', 'sleep', null,
 $t$I stay up late because it's the only time nobody needs anything from me.$t$,
 $t$I know I'll pay for it tomorrow. I do it anyway.$t$,
 array[$t$Revenge bedtime. It has a name, and nearly everyone does it.$t$,
       $t$I started taking twenty quiet minutes at lunch instead. It took some of the pull away from midnight.$t$]),
('health', 'unfiltered', 'fitness', null,
 $t$Walking counts. You don't have to suffer for it to be exercise.$t$,
 null,
 array[$t$Agree. My knees agree too.$t$,
       $t$Half an hour a day changed my sleep more than the gym ever did.$t$,
       $t$Slight push back: some days I need the hard session to clear my head. Both count.$t$]),
('health', 'unfiltered', 'recovery', null,
 $t$Rest days are training days. You're just not on camera.$t$,
 null,
 array[$t$Learned this the hard way with a stress fracture.$t$,
       $t$Putting this on my fridge.$t$]),
('health', 'unfinished', 'fitness', 'in_the_thick_of_it',
 $t$Week six of couch to 5K. I ran 20 minutes without stopping today.$t$,
 $t$Six weeks ago I couldn't run for one.$t$,
 array[$t$From one to twenty is huge. Keep going.$t$,
       $t$Week six is where it starts to feel possible. You're through the hardest part.$t$]),
('health', 'unfinished', 'mental-health', 'just_started',
 $t$Booked my first therapy session. It's on Tuesday.$t$,
 $t$I've written down three things I want to say, in case my mind goes blank.$t$,
 array[$t$Writing them down is such a good idea. Bring the list.$t$,
       $t$Booking it is often the hardest step. Well done.$t$,
       $t$It's fine if the first session feels awkward. It gets easier.$t$]),
('health', null, null, null,
 $t$Made jollof for one tonight and it came out perfect. Of course nobody was here to see it.$t$,
 null,
 array[$t$We saw it now. Congratulations to the pot.$t$,
       $t$Cooking properly for yourself is a kind of care.$t$]),
-- Wealth
('wealth', 'unspoken', 'family-money', null,
 $t$Every time my phone rings, part of me braces for someone asking for money.$t$,
 null,
 array[$t$That flinch is so real. I started keeping a set "family" budget each month so I can say yes or no without panic.$t$,
       $t$You're allowed to protect your own future too.$t$]),
('wealth', 'unspoken', 'debt', null,
 $t$Nobody in my life knows how much I owe.$t$,
 $t$I'm paying it down, slowly. I just can't say the number out loud yet.$t$,
 array[$t$Paying it down slowly is still paying it down. Proud of you.$t$,
       $t$When I finally told one person, it got lighter. Only when you're ready.$t$]),
('wealth', 'unspoken', 'spending', null,
 $t$I buy things when I'm anxious and return them when I'm calm.$t$,
 null,
 array[$t$The return trip is honestly progress.$t$,
       $t$Leaving things in the basket for 48 hours helped me a lot.$t$]),
('wealth', 'unfiltered', 'saving', null,
 $t$Saving is easier when the money leaves your account before you see it.$t$,
 null,
 array[$t$Standing order on payday. Best thing I ever set up.$t$,
       $t$Agree, but keep a buffer. Mine left before rent once.$t$,
       $t$Out of sight really is out of mind.$t$]),
('wealth', 'unfiltered', 'investing', null,
 $t$If someone guarantees you 30% a month, it's not an investment. It's a countdown.$t$,
 null,
 array[$t$Lost money to one of these in 2020. Listen to this.$t$,
       $t$The guaranteed part is always the giveaway.$t$,
       $t$Sharing this with my family group chat.$t$]),
('wealth', 'unfinished', 'saving', 'in_progress',
 $t$Emergency fund: three months of expenses saved. Aiming for six.$t$,
 $t$Started at zero in January.$t$,
 array[$t$From zero to three months in a year is brilliant.$t$,
       $t$Halfway is where it starts to feel real. Keep going.$t$]),
('wealth', 'unfinished', 'debt', 'almost_done',
 $t$Last credit card payment is next month. Four years of chipping away.$t$,
 null,
 array[$t$Four years of consistency. Celebrate this properly.$t$,
       $t$Come back and tell us when it says zero.$t$,
       $t$That last payment is going to feel amazing.$t$]),
('wealth', null, null, null,
 $t$Tried a no-spend weekend. Spent nothing but discovered my neighbourhood has a lovely free park.$t$,
 null,
 array[$t$The best things in the area are often the free ones.$t$,
       $t$I do one no-spend weekend a month now. It's become a little ritual.$t$]),
-- Learning
('learning', 'unspoken', 'study', null,
 $t$I went back to school at 34 and I'm the oldest in every class.$t$,
 $t$Some days I'm proud of it. Some days I just want to blend in.$t$,
 array[$t$You bring something the 19-year-olds can't, and they notice it.$t$,
       $t$Did my degree at 38. Nobody cared by week three.$t$]),
('learning', 'unspoken', 'career-change', null,
 $t$I'm retraining and I'm scared I've left it too late.$t$,
 null,
 array[$t$The time passes either way. Better to arrive somewhere you want to be.$t$,
       $t$Changed fields at 41. Still the best decision I've made.$t$,
       $t$You haven't left it too late if you're doing it.$t$]),
('learning', 'unspoken', 'languages', null,
 $t$I understand my grandmother's language but I'm too embarrassed to speak it back to her.$t$,
 null,
 array[$t$She will be so happy you're trying. Mistakes and all.$t$,
       $t$I started with greetings. Watching her face was worth every wrong word.$t$]),
('learning', 'unfiltered', 'study', null,
 $t$Taking notes on everything is not the same as learning it.$t$,
 null,
 array[$t$Closing the book and explaining it out loud is what made it stick for me.$t$,
       $t$Agree, though writing things down does help me remember. Maybe that's just me.$t$]),
('learning', 'unfiltered', 'new-skills', null,
 $t$You don't need talent to start. You need to be okay with being bad for a while.$t$,
 null,
 array[$t$Being bad for a while is the whole entry fee.$t$,
       $t$Needed this for my guitar practice today.$t$]),
('learning', 'unfinished', 'languages', 'in_progress',
 $t$Day 90 of learning French. I can order food. I can't understand the reply.$t$,
 null,
 array[$t$Ordering is the first win. Understanding the reply comes next.$t$,
       $t$French films with French subtitles helped my listening loads.$t$]),
('learning', 'unfinished', 'new-skills', 'just_started',
 $t$Signed up for a coding bootcamp. Week one: I've broken my laptop's settings twice.$t$,
 $t$Fixed them both times, so maybe that counts as learning.$t$,
 array[$t$Breaking it and fixing it is basically the job.$t$,
       $t$Week one is the hardest. You'll laugh about this by week six.$t$]),
('learning', null, null, null,
 $t$Finished my first book of the year in December. Still counts.$t$,
 null,
 array[$t$It absolutely counts. What was it?$t$,
       $t$One more than last year is progress.$t$]),
-- Creative
('creative', 'unspoken', 'sharing-work', null,
 $t$I've been writing songs for ten years and nobody has heard a single one.$t$,
 null,
 array[$t$Ten years means you've got a catalogue. Maybe start with one person you trust.$t$,
       $t$The first time I shared, my hands shook. Then it got easier.$t$]),
('creative', 'unspoken', 'creative-block', null,
 $t$I bought a camera in March and it's still in the box.$t$,
 $t$Every week it sits there I feel a little worse about it.$t$,
 array[$t$Take one photo of anything today. Break the seal.$t$,
       $t$The box is the hardest part. No pressure for the first photo to be good.$t$]),
('creative', 'unspoken', 'making', null,
 $t$I only feel like myself when I'm drawing, and I only draw on holidays.$t$,
 null,
 array[$t$Ten minutes on a Sunday counts as drawing too.$t$,
       $t$I keep a small sketchbook in my bag now. Bus rides became drawing time.$t$]),
('creative', 'unfiltered', 'craft', null,
 $t$Making something for free once doesn't mean it's worth nothing.$t$,
 null,
 array[$t$Saying this louder for the people asking for "exposure".$t$,
       $t$Free is a gift I choose to give. It's not my rate.$t$]),
('creative', 'unfiltered', 'sharing-work', null,
 $t$Likes are not feedback.$t$,
 $t$Ten honest comments beat a thousand hearts.$t$,
 array[$t$Agree. One friend telling me what didn't work taught me more than a viral post.$t$,
       $t$Mostly agree, though the hearts do keep me going on bad days.$t$]),
('creative', 'unfinished', 'making', 'in_the_thick_of_it',
 $t$Halfway through painting a mural on my sister's bedroom wall.$t$,
 $t$It currently looks like a disaster. Apparently that's normal at this stage.$t$,
 array[$t$The ugly middle is part of every good piece.$t$,
       $t$Please post it when it's done.$t$]),
('creative', 'unfinished', 'creative-block', 'starting_over',
 $t$Deleted the first draft of my novel. Starting again from chapter one.$t$,
 $t$Kept one paragraph. It's a good paragraph.$t$,
 array[$t$One good paragraph is a seed. Start from there.$t$,
       $t$Second drafts are where the real story turns up.$t$]),
('creative', null, null, null,
 $t$Sold my first crochet bag today. Ten hours of work, one very happy customer.$t$,
 null,
 array[$t$Your first sale. Congratulations.$t$,
       $t$I hope you charged for all ten hours.$t$]),
-- Spiritual
('spiritual', 'unspoken', 'doubt', null,
 $t$I still go to church every Sunday and I'm not sure I believe any more.$t$,
 null,
 array[$t$Showing up while you're unsure takes courage. You're not the only one in those pews.$t$,
       $t$Doubt sat beside my faith for years. In the end it made it more honest.$t$]),
('spiritual', 'unspoken', 'practice', null,
 $t$I pray most when things go wrong and forget completely when they're fine.$t$,
 null,
 array[$t$Same. I've started saying a short thank-you before bed to balance it out.$t$,
       $t$Honest of you to notice. That's the start of changing it.$t$]),
('spiritual', 'unspoken', 'purpose', null,
 $t$I don't know what my purpose is and everyone seems to expect me to have one by now.$t$,
 null,
 array[$t$A lot of people found theirs by doing, not by knowing. Keep doing.$t$,
       $t$I'm 45 and still working it out. That's allowed.$t$]),
('spiritual', 'unfiltered', 'community', null,
 $t$A community that can't handle your questions isn't the one to grow in.$t$,
 null,
 array[$t$The good ones welcome the questions.$t$,
       $t$Agree, though sometimes it's one person, not the whole community. Worth finding the right ones.$t$]),
('spiritual', 'unfiltered', 'faith', null,
 $t$Faith without rest is just another job.$t$,
 null,
 array[$t$Sabbath exists for a reason.$t$,
       $t$Needed this before another full weekend of church duties.$t$,
       $t$Rest is part of it, not a break from it.$t$]),
('spiritual', 'unfinished', 'practice', 'in_progress',
 $t$Thirty days of ten-minute morning silence. Day 18 today.$t$,
 $t$Most mornings my mind races for nine of the ten minutes. The tenth is worth it.$t$,
 array[$t$That tenth minute is the whole reason. Keep going.$t$,
       $t$Racing for nine minutes is normal. It shrinks.$t$]),
('spiritual', 'unfinished', 'community', 'just_started',
 $t$Joined a small Wednesday prayer group. Four of us, all strangers a month ago.$t$,
 null,
 array[$t$Small groups become family surprisingly fast.$t$,
       $t$Four is a lovely size. Everyone gets to speak.$t$]),
('spiritual', null, null, null,
 $t$Sat outside at dawn this morning before anyone was awake. First calm moment in weeks.$t$,
 null,
 array[$t$Dawn is the best-kept secret.$t$,
       $t$Thank you for sharing a calm moment. They're contagious.$t$]),
-- Adventure
('adventure', 'unspoken', 'moving-abroad', null,
 $t$I moved abroad for a better life and some days I can't remember what was wrong with the old one.$t$,
 null,
 array[$t$Both lives can be real. Missing home doesn't make the move a mistake.$t$,
       $t$Year two was my hardest. Year three felt like home.$t$]),
('adventure', 'unspoken', 'travel', null,
 $t$I've never left the country and I'm too embarrassed to say so at work.$t$,
 null,
 array[$t$Most people haven't. Travel is a privilege, not a measure of a person.$t$,
       $t$Your first trip will mean more because of it.$t$]),
('adventure', 'unspoken', 'new-experiences', null,
 $t$I say yes to everything on holiday and no to everything at home.$t$,
 null,
 array[$t$Try saying yes to one small thing at home this week. See how it feels.$t$,
       $t$Holiday-you is still you. Bring a little of that home.$t$]),
('adventure', 'unfiltered', 'solo-trips', null,
 $t$Everyone should eat alone in a restaurant at least once.$t$,
 null,
 array[$t$Did it in Accra last year. Best meal of my life, mostly because I paid attention to it.$t$,
       $t$Agree. Bring a book the first time, then try without.$t$]),
('adventure', 'unfiltered', 'travel', null,
 $t$The best trips are the ones where you plan half and leave the other half to chance.$t$,
 null,
 array[$t$Half a plan is my whole travel philosophy.$t$,
       $t$Mild disagreement: I plan everything and still love it. The chance finds you anyway.$t$]),
('adventure', 'unfinished', 'solo-trips', 'just_started',
 $t$Booked my first solo trip. Three nights in Cape Town in February.$t$,
 $t$I've already made a list of things to do and a list of reasons to cancel.$t$,
 array[$t$Throw away the second list.$t$,
       $t$Cape Town alone is magic. Go up Table Mountain early.$t$]),
('adventure', 'unfinished', 'new-experiences', 'in_progress',
 $t$Learning to swim at 29. Four lessons in. Still holding the wall.$t$,
 null,
 array[$t$Holding the wall is where everyone starts. You'll let go soon.$t$,
       $t$Learned at 33. Still one of my proudest things.$t$]),
('adventure', null, null, null,
 $t$Tried a new route home today and found a bakery I'll be visiting far too often.$t$,
 null,
 array[$t$The best discoveries are the accidental ones.$t$,
       $t$Please tell us what you ordered.$t$]);
