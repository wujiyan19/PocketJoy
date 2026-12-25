const assert = require('node:assert/strict');
const fs = require('node:fs');
const {fixture} = require('./test-performance.cjs');
const {steerTank,paceHillClimb}=require('./retention-game-controls.cjs');
const f=fixture(), {ExpansionModel,PLAYABLE_EXPANSION_IDS}=f.rules('Expansion');
const {ExpansionPiece}=f.load('entry/src/main/ets/model/game/ExpansionState.ets');
const {DriftLevels}=f.load('entry/src/main/ets/model/game/ToyLevelRules.ets');
const finalIds=require('./expansion-completion-catalog.cjs').games.map(g=>g[0]).filter(id=>PLAYABLE_EXPANSION_IDS.includes(id));
const cases=[], test=(name,run)=>cases.push({name,run});
const create=(id,level=1,seed=19)=>{const m=new ExpansionModel(f.rng(seed));m.start(id,level);return m;};
const copy=m=>JSON.stringify(m.state);
const run=(m,seconds,control=()=>{})=>{for(let i=0;i<seconds/0.008&&!m.state.outcome&&m.state.phase;i++){control(m,i);m.step(.008);if(i%32===0)assert(m.valid(m.state),`${m.state.id} frame ${i}`);}assert(m.valid(m.state),m.state.id);};
const wait=(m,limit=20)=>run(m,limit);

test('the available catalog contains exactly 60 unique games with complete active themed resources',()=>{
  assert.equal(PLAYABLE_EXPANSION_IDS.length,39);const games=f.data().getAllGames();assert.equal(games.length,60);assert.equal(new Set(games.map(g=>g.id)).size,60);
  for(const locale of ['base','zh_CN','en_US']){
    const entries=JSON.parse(fs.readFileSync(`entry/src/main/resources/${locale}/element/string.json`)).string;assert.equal(new Set(entries.map(e=>e.name)).size,entries.length);
    for(const id of PLAYABLE_EXPANSION_IDS)for(const suffix of ['name','desc','rules'])assert(entries.find(e=>e.name===`game_${id}_${suffix}`)?.value.length>0,`${locale}/${id}/${suffix}`);
  }
  for(const theme of ['base','dark'])for(const id of PLAYABLE_EXPANSION_IDS)assert(fs.readFileSync(`entry/src/main/resources/${theme}/media/game_${id}.svg`,'utf8').includes('<svg'),`${theme}/${id}`);
  for(const theme of ['base','dark']){const icons=finalIds.map(id=>fs.readFileSync(`entry/src/main/resources/${theme}/media/game_${id}.svg`,'utf8'));assert.equal(new Set(icons).size,finalIds.length);assert(icons.every(svg=>!svg.includes('<text')));}
});
for(const id of finalIds)for(const level of [0,1,2])test(`${id}/${level}: real input, runtime bounds and mid-game continuation`,()=>{
  const m=create(id,level);m.activate();
  if(id==='platformer'){m.tap(1);m.tap(2);}
  else if(id==='grapple')m.tap(0);
  else if(['shooter','tanks','survival','rollingball'].includes(id))m.aim(220,330);
  else if(id==='hillclimb')m.tap(0);
  else if(id==='spider')m.tap(900);
  else if(id==='freecell'){const top=m.state.piles[0].cards.at(-1);m.tap(top);m.tap(208);}
  else if(id==='xiangqi'){m.tap(54);m.tap(45);}
  else if(id==='chess'){m.tap(52);m.tap(36);}
  else if(id==='picturepuzzle'){m.tap(0);m.tap(1);}
  else m.tap(0);
  if(m.realtime())run(m,4);
  assert(m.valid(m.state),id);const receiver=create(id,level,35);receiver.restore(JSON.parse(copy(m)));assert(receiver.valid(receiver.state));assert.equal(copy(receiver),copy(m));
  const vm=f.vm('ExpansionViewModel');vm.init(id);assert(vm.importContinuation(JSON.stringify({version:1,state:m.state,recorded:false,paused:false})),id);
  const before=vm.exportContinuation();const bad=JSON.parse(before);bad.state.data.push(999999);assert.equal(vm.importContinuation(JSON.stringify(bad)),false,id);assert.equal(vm.exportContinuation(),before);vm.dispose();
});
test('platform gaps require jumping and legal controls complete every difficulty',()=>{
  const walking=create('platformer');walking.activate();walking.tap(1);run(walking,10);assert.equal(walking.state.outcome,2);
  for(const level of [0,1,2]){const m=create('platformer',level);m.activate();m.tap(1);run(m,20,(m)=>{const p=m.state.pieces[0];const platform=m.state.pieces.find(q=>q.kind===25&&p.x>=q.x-10&&p.x<=q.x+q.w+10&&Math.abs(p.y+p.r-q.y)<2);if(platform&&p.vy===0&&p.x>=platform.x+platform.w-30)m.tap(2);});assert.equal(m.state.outcome,1,`platformer/${level}`);}
});
test('grapple attaches to anchors, constrains rope length and can finish by chaining hooks',()=>{
  for(const level of [0,1,2]){const m=create('grapple',level);m.activate();m.tap(0);assert(m.state.selected>=0);run(m,25,(m)=>{const p=m.state.pieces[0];if(m.state.selected>=0){const a=m.state.pieces.find(q=>q.id===m.state.selected);assert(Math.hypot(p.x-a.x,p.y-a.y)<=p.age+2);if(p.x>a.x+35){m.tap(1);m.tap(0);}}else m.tap(0);});assert.equal(m.state.outcome,1,`grapple/${level}`);}
});
test('flappy gate collision and passing the last gate give different outcomes',()=>{
  const lose=create('flappy');lose.activate();lose.state.pieces[0].y=2;lose.step(.008);assert.equal(lose.state.outcome,2);
  const win=create('flappy');win.activate();win.state.cursor=win.state.goal-1;const g=win.state.pieces[1];g.x=35;g.age=0;win.state.pieces[0].y=230;win.step(.008);assert.equal(win.state.outcome,1);assert.equal(win.state.score,100);
});
test('fruit slicing follows a segment, awards fruit, fails on bombs and forgets a released stroke',()=>{
  const m=create('fruitslice');m.activate();const fruit=new ExpansionPiece();fruit.id=m.state.serial++;fruit.kind=30;fruit.x=180;fruit.y=230;fruit.r=20;m.state.pieces=[fruit];m.aim(100,230);m.aim(250,230);assert.equal(m.state.score,50);assert.equal(m.state.moves,1);m.releaseControls();assert.equal(m.state.target.length,0);
  assert.equal(m.state.pieces.length,0);assert(m.valid(m.state));
  fruit.alive=true;fruit.kind=31;m.state.pieces=[fruit];m.aim(150,230);m.aim(180,230);assert.equal(m.state.outcome,2);assert.equal(m.state.pieces.length,0);assert(m.valid(m.state));
});
test('rolling ball has wall response, hole loss and a reachable goal',()=>{
  const m=create('rollingball');m.activate();const wall=m.state.pieces.find(p=>p.kind===26);m.state.pieces[0].x=wall.x+100;m.state.pieces[0].y=wall.y-16.5;m.state.pieces[0].vy=100;m.step(.008);assert(m.state.pieces[0].vy<0);
  const hole=m.state.pieces.find(p=>p.kind===31);m.state.pieces[0].x=hole.x;m.state.pieces[0].y=hole.y;m.step(.008);assert.equal(m.state.outcome,2);
  const win=create('rollingball');win.activate();const p=win.state.pieces[0];const goal=win.state.pieces.find(p=>p.kind===27);p.x=goal.x;p.y=goal.y;win.step(.008);assert.equal(win.state.outcome,1);
});
test('combat bullets damage enemies and enemies damage the defense',()=>{
  for(const id of ['shooter','tanks','survival']){
    const m=create(id);m.activate();m.state.cursor=m.state.goal-1;const enemy=new ExpansionPiece();enemy.id=m.state.serial++;enemy.kind=33;enemy.x=180;enemy.y=100;enemy.r=15;enemy.w=1;enemy.age=2;
    const bullet=new ExpansionPiece();bullet.id=m.state.serial++;bullet.kind=34;bullet.x=180;bullet.y=100;bullet.r=5;bullet.owner=0;m.state.pieces.push(enemy,bullet);m.step(.008);assert(!m.state.pieces.some(p=>p.id===enemy.id));assert(m.state.score>=100);
    const hp=m.state.data[0];const contact=new ExpansionPiece();contact.id=m.state.serial++;contact.kind=33;contact.x=m.state.pieces[0].x;contact.y=m.state.pieces[0].y;contact.r=15;contact.w=1;contact.age=2;m.state.pieces.push(contact);m.step(.008);assert(m.state.data[0]<hp);
  }
});
test('paddle and hockey goals update the correct side and stop at the winning score',()=>{
  for(const id of ['pingpong','airhockey']){const m=create(id);m.activate();m.state.data[0]=m.state.goal-1;const b=m.state.pieces[0];b.x=180;b.y=-2;b.vy=-200;m.step(.008);assert.equal(m.state.outcome,1);assert.equal(m.state.data[0],m.state.goal);}
});
test('drift and hill climb can finish all difficulties through their actual controls',()=>{
  for(const level of [0,1,2]){
    const drift=create('drift',level);drift.activate();run(drift,55,m=>{const p=m.state.pieces[0],c=DriftLevels.center(m.state,m.state.time);if((p.x>c+8&&p.vx>0)||(p.x<c-8&&p.vx<0))m.tap(0);});assert.equal(drift.state.outcome,1);
    const hill=create('hillclimb',level);hill.activate();run(hill,40,paceHillClimb);assert.equal(hill.state.outcome,1);hill.releaseControls();assert.equal(hill.state.selected,-1);
  }
});
test('chess castling, transit attacks, en passant and each promotion obey king safety',()=>{
  const m=create('chess');m.state.board.fill(0);m.state.board[60]=1;m.state.board[4]=11;m.state.board[56]=m.state.board[63]=3;assert(m.chess.legal(m.state,60,62));m.state.board[5]=13;assert(!m.chess.legal(m.state,60,62));m.state.board[5]=0;m.tap(60);m.tap(62);assert.equal(m.state.board[62],1);assert.equal(m.state.board[61],3);assert.equal(m.state.data[0],1);
  const ep=create('chess');ep.state.board.fill(0);ep.state.board[60]=1;ep.state.board[4]=11;ep.state.board[28]=6;ep.state.board[27]=16;ep.state.data[6]=20;ep.tap(28);ep.tap(19);assert.equal(ep.state.board[27],0);assert.equal(ep.state.board[19],6);assert(ep.valid(ep.state));
  for(let choice=0;choice<4;choice++){const promo=create('chess');promo.state.board.fill(0);promo.state.board[60]=1;promo.state.board[7]=11;promo.state.board[8]=6;promo.choose(choice);promo.tap(8);promo.tap(0);assert.equal(promo.state.board[0],choice+2);}
  const pin=create('chess');pin.state.board.fill(0);pin.state.board[60]=1;pin.state.board[4]=11;pin.state.board[12]=13;pin.state.board[52]=3;assert(!pin.chess.legal(pin.state,52,51));assert(pin.chess.legal(pin.state,52,44));
});
test('chess distinguishes checkmate from stalemate and xiangqi applies blocking and facing restrictions',()=>{
  const m=create('chess');m.state.board.fill(0);m.state.board[63]=1;m.state.board[45]=11;m.state.board[54]=12;assert(m.chess.checked(m.state,1));assert.equal(m.chess.moves(m.state,1).length,0);
  m.state.board[54]=0;m.state.board[46]=12;assert(!m.chess.checked(m.state,1));assert.equal(m.chess.moves(m.state,1).length,0);
  const x=create('xiangqi');x.state.board.fill(0);x.state.board[85]=1;x.state.board[4]=11;x.state.board[49]=5;assert(!x.chess.legal(x.state,49,48));assert(x.chess.legal(x.state,49,40));
  x.state.board[82]=4;x.state.board[73]=7;assert(!x.chess.legal(x.state,82,65));x.state.board[83]=3;assert(!x.chess.legal(x.state,83,63));
  x.state.board[64]=6;x.state.board[10]=15;x.state.board[37]=7;assert(x.chess.legal(x.state,64,10));x.state.board[37]=0;assert(!x.chess.legal(x.state,64,10));
});
test('spider and freecell ignore invalid inputs and preserve valid terminal states',()=>{
  for(const id of ['spider','freecell']){
    const m=create(id,2,19);const before=copy(m);
    for(const invalid of [-1,0.5,1001,NaN,Infinity])m.cards.tap(m.state,invalid);
    assert.equal(copy(m),before);
    m.state.outcome=2;const ended=copy(m);m.cards.tap(m.state,0);assert.equal(copy(m),ended);assert(m.cards.valid(m.state));
  }
});
test('spider completes all eight runs and rejects stock deals with an empty column',()=>{
  const m=create('spider');for(const pile of m.state.piles)pile.cards=[];m.state.pieces.forEach(p=>p.w=1);for(let group=0;group<8;group++)m.state.piles[group].cards=Array.from({length:13},(_,i)=>group*13+12-i);m.state.piles[0].cards.pop();m.state.piles[8].cards=[0];m.tap(0);m.tap(200);assert.equal(m.state.outcome,1);assert.equal(m.state.data[0],8);assert(m.valid(m.state));
  const blocked=create('spider');blocked.state.piles[1].cards.push(...blocked.state.piles[0].cards);blocked.state.piles[0].cards=[];const before=copy(blocked);blocked.tap(900);assert.equal(copy(blocked),before);
});
test('freecell capacity depends on vacant cells and foundations complete all four suits',()=>{
  const m=create('freecell');for(const pile of m.state.piles)pile.cards=[];const moving=[24,10,22],used=[...moving,12];m.state.piles[0].cards=moving;m.state.piles[1].cards=[12];let next=0;for(let pile=2;pile<12;pile++){while(used.includes(next))next++;m.state.piles[pile].cards=[next];used.push(next++);}m.state.piles[0].cards.unshift(...Array.from({length:52},(_,i)=>i).filter(i=>!used.includes(i)));
  m.tap(24);m.tap(201);assert.equal(m.state.piles[1].cards.length,1);for(let pile=8;pile<12;pile++){m.state.piles[2].cards.push(...m.state.piles[pile].cards);m.state.piles[pile].cards=[];}m.tap(201);assert.equal(m.state.piles[1].cards.length,4);assert(m.valid(m.state));
  const win=create('freecell');for(const pile of win.state.piles)pile.cards=[];for(let suit=0;suit<4;suit++){win.state.piles[12+suit].cards=Array.from({length:12},(_,r)=>suit*13+r);win.state.piles[suit].cards=[suit*13+12];}for(let suit=0;suit<4;suit++){win.tap(suit*13+12);win.tap(900);}assert.equal(win.state.outcome,1);assert(win.valid(win.state));
});
test('picturepuzzle/0..2: 100 seeded complete solutions',()=>{
  for(const level of [0,1,2])for(let seed=1;seed<=100;seed++){const m=create('picturepuzzle',level,seed);for(let i=0;i<m.state.board.length&&!m.state.outcome;i++){if(m.state.board[i]!==i){m.tap(i);m.tap(m.state.board.indexOf(i));}}assert.equal(m.state.outcome,1);assert(m.valid(m.state));}
});
test('beat jump and audible melody finish through correctly timed input, and wrong notes fail',()=>{
  for(const id of ['beatjump','melody']){const m=create(id,2);m.activate();let guard=0;while(!m.state.outcome&&guard++<30000){if(id==='beatjump'&&Math.abs(m.state.cooldown)<.008)m.tap(m.state.target[m.state.cursor]);if(id==='melody'&&m.state.phase===0)m.tap(m.state.target[m.state.data[0]]);if(m.state.phase)m.step(.008);}assert.equal(m.state.outcome,1);assert(m.valid(m.state));}
  const vm=f.vm('ExpansionViewModel');vm.init('melody');let notes=[],stops=0;vm.setToneCallbacks(n=>notes.push(n),()=>stops++);vm.startGame();vm.activate();for(let i=0;i<30;i++)vm.advance(100);assert.equal(notes.length,3);assert.equal(vm.state.phase,0);vm.onAppHidden();assert(stops>0);vm.dispose();
  const source=create('melody');source.activate();source.step(.008);const paused=f.vm('ExpansionViewModel');paused.init('melody');let replay=0;paused.setToneCallbacks(()=>replay++,()=>{});assert(paused.importContinuation(JSON.stringify({version:1,state:source.state,recorded:false,paused:false})));assert(paused.paused);assert.equal(replay,0);paused.dispose();
  for(let i=0;i<4;i++){const wav=fs.readFileSync(`entry/src/main/resources/rawfile/expansion_tone_${i}.wav`);assert.equal(wav.toString('ascii',0,4),'RIFF');assert.equal(wav.readUInt32LE(24),22050);assert.equal(wav.readUInt16LE(34),16);assert.equal(wav.length,wav.readUInt32LE(40)+44);}
});
test('fishing reacts to bites, manages tension, lands five fish and loses on three missed hooks',()=>{
  const m=create('fishing',2);let steps=0;while(!m.state.outcome&&steps++<30000){if(m.state.data[0]===0)m.tap(0);if(m.state.data[0]===2)m.tap(0);if(m.state.data[0]===3)m.tap(m.state.data[2]<62?1:2);m.step(.008);}assert.equal(m.state.outcome,1);assert.equal(m.state.cursor,5);assert(m.valid(m.state));
  const fail=create('fishing');for(let i=0;i<3;i++){fail.tap(0);run(fail,10);}assert.equal(fail.state.outcome,2);
});

for(const id of ['flappy','rollingball','shooter','tanks','survival'])test(`${id}: actual controls clear complete courses at every difficulty`,()=>{
  for(const level of [0,1,2]){
    const m=create(id,level);m.activate();let waypoint=0;const path=id==='rollingball'?Array.from({length:m.state.target.length/2},(_,i)=>m.state.target.slice(i*2,i*2+2)):[];
    run(m,120,(m,i)=>{
      const p=m.state.pieces[0],enemies=m.state.pieces.filter(q=>q.kind===33),t=i*.008;
      if(id==='flappy'){const g=m.state.pieces.filter(q=>q.kind===29&&q.x+q.w/2>p.x-p.r).sort((a,b)=>a.x-b.x)[0];if(g&&p.y>g.y+18&&p.vy>0)m.tap(0);}
      if(id==='rollingball'){const w=path[Math.min(waypoint,path.length-1)];if(Math.hypot(p.x-w[0],p.y-w[1])<12)waypoint++;m.aim(w[0],w[1]);}
      if(id==='shooter'&&enemies.length)m.aim(enemies[0].x,420);
      if(id==='tanks'&&i%12===0)steerTank(m);
      if(id==='survival'){m.aim(180+Math.sin(t*.6)*145,370+Math.cos(t*.6)*50);if(m.state.data[1]>=20)m.tap(m.state.data[0]<2?2:m.state.board[0]<2?0:1);}
    });assert.equal(m.state.outcome,1,`${id}/${level}`);
  }
});
for(const id of finalIds.filter(id=>create(id).realtime()))test(`${id}: frame source stops on pause, background, exit and disposal; active continuation restores paused`,()=>{
  let callback=null,running=false,disposed=false;const frame={start(fn){callback=fn;running=true;},stop(){running=false;},dispose(){disposed=true;running=false;}};
  const vm=f.vm('ExpansionViewModel');vm.init(id,frame);vm.startGame();
  vm.activate();if(id==='fishing')vm.tap(0);
  assert(running);callback(100);vm.setDragging(true);vm.togglePause();assert(!vm.dragging&&!running);const paused=vm.exportContinuation();callback(100);vm.tap(0);vm.aim(60,60);assert.equal(vm.exportContinuation(),paused);
  vm.togglePause();assert(running);vm.onAppHidden();assert(!running);const hidden=vm.exportContinuation();callback(100);assert.equal(vm.exportContinuation(),hidden);vm.onAppShown();assert(running);
  assert(vm.requestBack());assert(!running);const confirming=vm.exportContinuation();callback(100);assert.equal(vm.exportContinuation(),confirming);vm.dismissExitConfirm();assert(running);
  const receiver=f.vm('ExpansionViewModel');receiver.init(id);assert(receiver.importContinuation(vm.exportContinuation()));assert(receiver.paused);
  vm.dispose();assert(disposed&&!running);const destroyed=vm.exportContinuation();callback(100);assert.equal(vm.exportContinuation(),destroyed);receiver.dispose();
});
test('native note service waits for every loaded pitch, closes raw handles and cancels pending playback on background',async()=>{
  const a=fixture();let complete=null,serial=0,resolvePlay=null;const closed=[],stopped=[],ready=[];
  const pool={on(event,cb){if(event==='loadComplete')complete=cb;},async load(fd,offset,length){assert.equal(offset,0);assert(length>0);const id=++serial;complete(id);return id;},play(id){assert(id>=1&&id<=4);return new Promise(resolve=>resolvePlay=resolve);},async stop(id){stopped.push(id);},async release(){}};
  a.native['@kit.MediaKit']={media:{async createSoundPool(count,info){assert.equal(count,4);assert.equal(info.usage,99);return pool;}}};a.native['@kit.AudioKit']={audio:{StreamUsage:{STREAM_USAGE_GAME:99}}};
  const Tone=a.load('entry/src/main/ets/common/ExpansionTonePlayer.ets').ExpansionTonePlayer,tones=new Tone();tones.onReady=value=>ready.push(value);
  await tones.init({async getRawFd(path){return {fd:10,offset:0,length:12368};},async closeRawFd(path){closed.push(path);}});assert.equal(closed.length,4);assert.equal(ready.at(-1),true);
  const playing=tones.play(2);assert(resolvePlay);await tones.stop();resolvePlay(72);await playing;assert(stopped.includes(72));await tones.dispose();await tones.play(0);assert.equal(stopped.length,1);
});
test('native note service handles load failure and releases a pool created after disposal',async()=>{
  const a=fixture();let released=0,closed=0,resolveCreate=null;const pool={on(){},async load(){throw new Error('load failed');},async release(){released++;}};
  a.native['@kit.MediaKit']={media:{async createSoundPool(){return pool;}}};a.native['@kit.AudioKit']={audio:{StreamUsage:{STREAM_USAGE_GAME:99}}};
  const Tone=a.load('entry/src/main/ets/common/ExpansionTonePlayer.ets').ExpansionTonePlayer,broken=new Tone();let ready=true;broken.onReady=v=>ready=v;
  await broken.init({async getRawFd(){return {fd:1,offset:0,length:44};},async closeRawFd(){closed++;}});assert.equal(ready,false);assert.equal(closed,1);await broken.dispose();assert.equal(released,1);
  a.native['@kit.MediaKit'].media.createSoundPool=()=>new Promise(resolve=>resolveCreate=resolve);const late=new Tone();const loading=late.init({});await late.dispose();resolveCreate(pool);await loading;assert.equal(released,2);
});
async function main(){let failed=0;for(const t of cases){try{await t.run();console.log(`PASS ${t.name}`);}catch(e){failed++;console.error(`FAIL ${t.name}: ${e.stack}`);}}console.log(`${cases.length-failed}/${cases.length} completion checks passed`);if(failed)process.exitCode=1;}main().catch(e=>{console.error(e);process.exitCode=1;});
