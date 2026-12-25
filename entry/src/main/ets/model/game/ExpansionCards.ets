import { ExpansionState, ExpansionPiece, ExpansionPile } from './ExpansionState';
import { RandomSource } from './RandomSource';
import { ContinuationValidation as V } from '../../common/GameSessionTransfer';

export const CARD_IDS: string[] = ['spider', 'freecell'];
export function spiderCardSuit(level: number, card: number): number {
  if (level <= 0) { return 0; }
  if (level === 1) { return Math.floor(card / 13) % 2; }
  return Math.floor(card / 13) % 4;
}
export class ExpansionCards {
  private random: RandomSource;
  constructor(random: RandomSource) { this.random = random; }
  private pick(n: number): number { return Math.min(n - 1, Math.max(0, Math.floor(this.random.next() * n))); }
  private deck(n: number): number[] {
    const deck: number[] = new Array<number>(n).fill(0).map((v: number, i: number) => i);
    for (let i: number = n - 1; i > 0; i--) { const j: number = this.pick(i + 1); const temp: number = deck[i]; deck[i] = deck[j]; deck[j] = temp; } return deck;
  }
  private piles(s: ExpansionState, n: number): void { for (let i: number = 0; i < n; i++) { s.piles.push(new ExpansionPile()); } }
  private cardPieces(s: ExpansionState, n: number, face: number): void {
    for (let i: number = 0; i < n; i++) { const p: ExpansionPiece = new ExpansionPiece(); p.id = i; p.kind = 51; p.w = face; s.pieces.push(p); } s.serial = n + 1;
  }
  start(s: ExpansionState): void {
    s.cols = 6; s.rows = 6;
    const spider: boolean = s.id === 'spider'; s.goal = spider ? 104 : 52; this.cardPieces(s, s.goal, spider ? 0 : 1); this.piles(s, spider ? 12 : 16);
    const deck: number[] = this.deck(s.goal);
    if (spider) {
      for (let i: number = 0; i < 54; i++) { s.piles[i % 10].cards.push(deck[i]); }
      for (let i: number = 0; i < 10; i++) { const cards: number[] = s.piles[i].cards; s.pieces[cards[cards.length - 1]].w = 1; }
      s.piles[10].cards = deck.slice(54); s.data = [0];
    } else { deck.forEach((card: number, i: number) => { s.piles[i % 8].cards.push(card); }); s.data = [0]; }
  }
  private pileOf(s: ExpansionState, card: number): number { return s.piles.findIndex((pile: ExpansionPile) => pile.cards.includes(card)); }
  private rank(card: number): number { return card % 13; }
  private red(card: number): boolean { return Math.floor(card / 13) === 1 || Math.floor(card / 13) === 2; }
  private tail(s: ExpansionState, pile: number, from: number): boolean {
    const cards: number[] = s.piles[pile].cards; if (from < 0 || from >= cards.length) { return false; }
    for (let i: number = from; i < cards.length; i++) {
      if (s.pieces[cards[i]].w !== 1) { return false; }
      if (i > from) {
        if (this.rank(cards[i - 1]) !== this.rank(cards[i]) + 1) { return false; }
        if (s.id === 'freecell' && this.red(cards[i - 1]) === this.red(cards[i])) { return false; }
        if (s.id === 'spider' && spiderCardSuit(s.level, cards[i - 1]) !== spiderCardSuit(s.level, cards[i])) { return false; }
      }
    }
    return true;
  }
  canAutoCompleteFreecell(s: ExpansionState): boolean {
    if (s.id !== 'freecell' || s.outcome !== 0 || s.piles.length < 16) { return false; }
    for (let col: number = 0; col < 8; col++) {
      const cards: number[] = s.piles[col].cards;
      for (let i: number = 1; i < cards.length; i++) {
        if (this.rank(cards[i - 1]) < this.rank(cards[i])) { return false; }
      }
    }
    return true;
  }
  private autoCompleteFreecell(s: ExpansionState): void {
    for (let step: number = 0; step < 60 && s.outcome === 0; step++) {
      let bestCard: number = -1;
      let bestRank: number = 99;
      for (let p: number = 0; p < 12; p++) {
        const cards: number[] = s.piles[p].cards;
        if (cards.length === 0) { continue; }
        const top: number = cards[cards.length - 1];
        const dest: number = 12 + Math.floor(top / 13);
        if (this.rank(top) === s.piles[dest].cards.length && this.rank(top) < bestRank) {
          bestRank = this.rank(top);
          bestCard = top;
        }
      }
      if (bestCard < 0) { break; }
      s.selected = bestCard;
      if (!this.tableMove(s, 12 + Math.floor(bestCard / 13))) { s.selected = -1; break; }
    }
  }
  private quickTapCard(s: ExpansionState, card: number): void {
    if (card < 0 || card >= s.pieces.length || s.pieces[card].w === 0) { return; }
    const fromPile: number = this.pileOf(s, card);
    if (fromPile < 0) { return; }
    const cards: number[] = s.piles[fromPile].cards;
    if (s.id === 'freecell') {
      if (fromPile >= 12 || cards[cards.length - 1] !== card) { return; }
      s.selected = card;
      if (this.tableMove(s, 12 + Math.floor(card / 13))) { return; }
      if (fromPile < 8) {
        for (let slot: number = 8; slot < 12; slot++) {
          if (s.piles[slot].cards.length === 0 && this.tableMove(s, slot)) { return; }
        }
      }
      s.selected = -1;
      return;
    }
    if (fromPile >= 10) { return; }
    const from: number = cards.indexOf(card);
    if (!this.tail(s, fromPile, from)) { return; }
    const cardRank: number = this.rank(card);
    const cardSuit: number = spiderCardSuit(s.level, card);
    let sameSuitDest: number = -1;
    let rankDest: number = -1;
    let emptyDest: number = -1;
    for (let col: number = 0; col < 10; col++) {
      if (col === fromPile) { continue; }
      const target: number[] = s.piles[col].cards;
      if (target.length === 0) {
        if (emptyDest < 0) { emptyDest = col; }
      } else {
        const top: number = target[target.length - 1];
        if (this.rank(top) === cardRank + 1) {
          if (spiderCardSuit(s.level, top) === cardSuit && sameSuitDest < 0) { sameSuitDest = col; }
          else if (rankDest < 0) { rankDest = col; }
        }
      }
    }
    const dest: number = sameSuitDest >= 0 ? sameSuitDest : rankDest >= 0 ? rankDest : emptyDest;
    if (dest >= 0) {
      s.selected = card;
      if (!this.tableMove(s, dest)) { s.selected = -1; }
    } else {
      s.selected = -1;
    }
  }
  private reveal(s: ExpansionState, pile: number): void { const cards: number[] = s.piles[pile].cards; if (cards.length > 0) { s.pieces[cards[cards.length - 1]].w = 1; } }
  private spiderRuns(s: ExpansionState): void {
    for (let pile: number = 0; pile < 10; pile++) {
      const cards: number[] = s.piles[pile].cards; const start: number = cards.length - 13;
      if (start >= 0 && this.rank(cards[start]) === 12 && this.tail(s, pile, start)) { s.piles[11].cards.push(...cards.splice(start, 13)); s.data[0]++; s.score += 500; this.reveal(s, pile); }
    }
    if (s.data[0] === 8) { s.outcome = 1; s.score += Math.max(100, 1200 - s.moves * 4); }
  }
  private tableMove(s: ExpansionState, destination: number): boolean {
    const fromPile: number = this.pileOf(s, s.selected); if (fromPile < 0 || fromPile === destination || destination >= s.piles.length) { return false; }
    const source: number[] = s.piles[fromPile].cards; const from: number = source.indexOf(s.selected); const moving: number[] = source.slice(from);
    if (s.id === 'spider') {
      if (fromPile >= 10 || destination >= 10 || !this.tail(s, fromPile, from)) { return false; }
      const target: number[] = s.piles[destination].cards; if (target.length > 0 && this.rank(target[target.length - 1]) !== this.rank(s.selected) + 1) { return false; }
    } else {
      if (fromPile >= 12 || !this.tail(s, fromPile, from)) { return false; }
      const target: number[] = s.piles[destination].cards;
      if (destination >= 12) { if (moving.length !== 1 || Math.floor(s.selected / 13) !== destination - 12 || this.rank(s.selected) !== target.length) { return false; } }
      else if (destination >= 8) { if (moving.length !== 1 || target.length !== 0) { return false; } }
      else {
        if (target.length > 0 && (this.red(target[target.length - 1]) === this.red(s.selected) || this.rank(target[target.length - 1]) !== this.rank(s.selected) + 1)) { return false; }
        const free: number = s.piles.slice(8, 12).filter((pile: ExpansionPile) => pile.cards.length === 0).length;
        const columns: number = s.piles.slice(0, 8).filter((pile: ExpansionPile, i: number) => pile.cards.length === 0 && i !== destination).length;
        if (moving.length > (free + 1) * Math.pow(2, columns)) { return false; }
      }
    }
    source.splice(from); s.piles[destination].cards.push(...moving); this.reveal(s, fromPile); s.selected = -1; s.moves++;
    if (s.id === 'spider') { this.spiderRuns(s); } else { s.score = s.piles.slice(12).reduce((sum: number, pile: ExpansionPile) => sum + pile.cards.length * 50, 0); if (s.piles.slice(12).every((pile: ExpansionPile) => pile.cards.length === 13)) { s.outcome = 1; s.score += Math.max(100, 1200 - s.moves * 6); } }
    return true;
  }
  tap(s: ExpansionState, at: number): void {
    if (!V.integer(at, 0, 1000) || s.outcome !== 0) { return; }
    if (at === 900) {
      if (s.id === 'freecell') { if (s.selected >= 0) { this.tableMove(s, 12 + Math.floor(s.selected / 13)); } return; }
      const tableauCount: number = s.piles.slice(0, 10).reduce((sum: number, pile: ExpansionPile) => sum + pile.cards.length, 0);
      const hasEmptyColumn: boolean = s.piles.slice(0, 10).some((pile: ExpansionPile) => pile.cards.length === 0);
      if (s.piles[10].cards.length === 0 || (hasEmptyColumn && tableauCount >= 10)) { return; }
      for (let col: number = 0; col < 10 && s.piles[10].cards.length > 0; col++) { const card: number = s.piles[10].cards.shift() ?? 0; s.pieces[card].w = 1; s.piles[col].cards.push(card); } s.moves++; s.selected = -1; this.spiderRuns(s); return;
    }
    if (at === 901) {
      if (this.canAutoCompleteFreecell(s)) { this.autoCompleteFreecell(s); }
      return;
    }
    if (at >= 300 && at < 404) { this.quickTapCard(s, at - 300); return; }
    if (at >= 200 && at < 200 + (s.id === 'spider' ? 10 : 16)) { this.tableMove(s, at - 200); return; }
    if (at >= s.pieces.length || s.pieces[at].w === 0) { return; } const pile: number = this.pileOf(s, at); if (pile < 0 || pile >= (s.id === 'spider' ? 10 : 12)) { return; }
    if (s.selected === at) { s.selected = -1; return; }
    if (s.selected >= 0 && this.pileOf(s, s.selected) !== pile) {
      if (!this.tableMove(s, pile) && this.tail(s, pile, s.piles[pile].cards.indexOf(at))) { s.selected = at; }
    } else if (this.tail(s, pile, s.piles[pile].cards.indexOf(at))) { s.selected = at; }
  }
  valid(s: ExpansionState): boolean {
    if (!CARD_IDS.includes(s.id) || s.cols !== 6 || s.rows !== 6 || s.phase !== 0 || s.tray.length !== 0 || s.target.length !== 0) { return false; }
    const spider: boolean = s.id === 'spider'; const count: number = spider ? 104 : 52;
    if (s.goal !== count || s.pieces.length !== count || s.piles.length !== (spider ? 12 : 16) || s.board.length !== 0 || !V.numbers(s.data, 1, 0, 8) || s.selected >= count ||
      s.pieces.some((p: ExpansionPiece, i: number) => p.id !== i || p.kind !== 51 || !V.integer(p.w, 0, 1))) { return false; }
    const all: number[] = [];
    for (let i: number = 0; i < s.piles.length; i++) { if (!s.piles[i] || !V.numbers(s.piles[i].cards, s.piles[i].cards.length, 0, count - 1)) { return false; } all.push(...s.piles[i].cards); }
    if (all.length !== count || new Set<number>(all).size !== count) { return false; }
    if (spider) { return s.piles[11].cards.length === s.data[0] * 13; }
    return s.piles.slice(8, 12).every((pile: ExpansionPile) => pile.cards.length <= 1) && s.piles.slice(12).every((pile: ExpansionPile, suit: number) => pile.cards.every((card: number, rank: number) => Math.floor(card / 13) === suit && card % 13 === rank));
  }
}
