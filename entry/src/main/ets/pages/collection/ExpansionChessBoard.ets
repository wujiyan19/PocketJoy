import { ChessDataIndex } from '../../model/game/ExpansionStateCodes';
import { ExpansionViewModel } from '../../viewmodel/ExpansionViewModel';
import { ChessPieceMove } from '../../viewmodel/ChessPieceMove';
import { SemanticColors, FontTokens, SpacingTokens, RadiusTokens } from '../../common/DesignTokens';
import { HarmonyMotion } from '../../common/HarmonyMotion';
import { ExpansionArt } from '../../common/ExpansionArt';
import { range } from '../../common/Range';
import { GameArtTile } from '../../components/GameArtTile';

@ComponentV2
export struct ExpansionChessBoard {
  @Param gameId: string = '';
  @Param vm: ExpansionViewModel = new ExpansionViewModel();
  @Local boardWidth: number = 320;
  @Local boardHeight: number = 320;
  @Local moving: ChessPieceMove[] = [];
  @Local before: number[] = [];
  @Local progress: number = 0;
  @Local pieceScale: number = 1;
  @Local lift: number = 0;
  @Local captureOpacity: number = 1;
  @Local active: boolean = false;
  @Local promotionOpen: boolean = false;
  private promotionTarget: number = -1;
  private mounted: boolean = false;
  private startTimer: number = -1;
  private generation: number = 0;
  private moveSerial: number = -1;
  private gap: number = 1;
  private liftScale: number = 1.16;
  private liftOffset: number = -5;
  private pickupDuration: number = 90;
  private travelDuration: number = 260;
  private travelPerCell: number = 24;
  private maxTravelDuration: number = 420;
  private landingDuration: number = 130;

  aboutToAppear(): void {
    this.mounted = true;
    const context = this.getUIContext();
    this.gap = this.gameId === 'xiangqi' ? 0 : HarmonyMotion.value(context, $r('app.float.chess_board_gap'), 1);
    this.liftScale = HarmonyMotion.value(context, $r('app.float.chess_move_lift_scale'), 1.16);
    this.liftOffset = HarmonyMotion.value(context, $r('app.float.chess_move_lift_offset'), -5);
    this.pickupDuration = HarmonyMotion.value(context, $r('app.float.chess_move_pickup_duration'), 90);
    this.travelDuration = HarmonyMotion.value(context, $r('app.float.chess_move_travel_duration'), 260);
    this.travelPerCell = HarmonyMotion.value(context, $r('app.float.chess_move_travel_per_cell'), 24);
    this.maxTravelDuration = HarmonyMotion.value(context, $r('app.float.chess_move_max_travel_duration'), 420);
    this.landingDuration = HarmonyMotion.value(context, $r('app.float.chess_move_landing_duration'), 130);
    this.animationChanged();
  }
  aboutToDisappear(): void {
    this.mounted = false; this.cancel(false);
  }
  cancel(animate: boolean = true): void {
    this.generation++;
    if (this.startTimer >= 0) { clearTimeout(this.startTimer); this.startTimer = -1; }
    this.active = false;
    if (animate) {
      this.getUIContext().animateTo({ duration: 0 }, () => {
        this.progress = 0; this.pieceScale = 1; this.lift = 0; this.captureOpacity = 1;
      });
    } else {
      this.progress = 0; this.pieceScale = 1; this.lift = 0; this.captureOpacity = 1;
    }
  }
  @Monitor('vm.chessAnimationSerial')
  animationChanged(): void {
    if (!this.mounted) { return; }
    this.cancel();
    if (!this.vm.chessAnimating) { return; }
    this.moveSerial = this.vm.chessAnimationSerial;
    this.moving = this.vm.chessMoves.slice(); this.before = this.vm.chessBoardBefore.slice(); this.active = true;
    const generation: number = this.generation;
    const serial: number = this.moveSerial;
    // Mount the overlay at its source before starting compositor-only keyframes.
    this.startTimer = setTimeout(() => {
      this.startTimer = -1;
      if (!this.mounted || generation !== this.generation || serial !== this.vm.chessAnimationSerial) { return; }
      this.getUIContext().keyframeAnimateTo({ iterations: 1, onFinish: () => {
        if (!this.mounted || generation !== this.generation || serial !== this.vm.chessAnimationSerial) { return; }
        this.active = false; this.vm.finishChessAnimation(serial);
      } }, [
        { duration: this.pickupDuration, curve: Curve.EaseOut, event: () => { this.pieceScale = this.liftScale; this.lift = this.liftOffset; } },
        { duration: this.moveDuration(), curve: Curve.EaseInOut, event: () => { this.progress = 1; } },
        { duration: this.landingDuration, curve: Curve.EaseInOut, event: () => { this.pieceScale = 1; this.lift = 0; this.captureOpacity = 0; } }
      ]);
    }, 16);
  }
  moveDuration(): number {
    let distance: number = 1;
    this.moving.forEach((move: ChessPieceMove) => {
      distance = Math.max(distance, Math.abs(move.to % this.vm.state.cols - move.from % this.vm.state.cols),
        Math.abs(Math.floor(move.to / this.vm.state.cols) - Math.floor(move.from / this.vm.state.cols)));
    });
    return Math.min(this.maxTravelDuration, this.travelDuration + distance * this.travelPerCell);
  }
  measure(area: Area): void {
    const width: number = Number(area.width);
    const height: number = Number(area.height);
    if (Number.isFinite(width) && Number.isFinite(height) && width > 0 && height > 0 &&
      (Math.abs(width - this.boardWidth) > 0.1 || Math.abs(height - this.boardHeight) > 0.1)) {
      // A resize settles the current move instead of changing layout during its animation.
      if (this.active) { this.cancel(); this.vm.finishChessAnimation(this.moveSerial); }
      this.boardWidth = width; this.boardHeight = height;
    }
  }
  cellSize(): number { return (this.boardWidth - (this.vm.state.cols - 1) * this.gap) / this.vm.state.cols; }
  cellHeight(): number { return (this.boardHeight - (this.vm.state.rows - 1) * this.gap) / this.vm.state.rows; }
  logicalCell(visualRow: number, visualCol: number): number {
    if (this.vm.state.variant === 1) {
      return (this.vm.state.rows - 1 - visualRow) * this.vm.state.cols + (this.vm.state.cols - 1 - visualCol);
    }
    return visualRow * this.vm.state.cols + visualCol;
  }
  coordinate(cell: number, horizontal: boolean): number {
    const col: number = this.vm.state.variant === 1 ? (this.vm.state.cols - 1 - (cell % this.vm.state.cols)) : (cell % this.vm.state.cols);
    const row: number = this.vm.state.variant === 1 ? (this.vm.state.rows - 1 - Math.floor(cell / this.vm.state.cols)) : Math.floor(cell / this.vm.state.cols);
    return (horizontal ? col : row) * ((horizontal ? this.cellSize() : this.cellHeight()) + this.gap);
  }
  moveOffset(move: ChessPieceMove, horizontal: boolean): number {
    const from: number = this.coordinate(move.from, horizontal);
    return from + (this.coordinate(move.to, horizontal) - from) * this.progress + (horizontal ? 0 : this.lift);
  }
  displayPiece(cell: number): number {
    if (!this.active) { return this.vm.state.board[cell]; }
    return this.moving.some((move: ChessPieceMove) => move.from === cell) ? 0 : this.before[cell];
  }
  cellOpacity(cell: number): number {
    return this.active && this.before[cell] > 0 && this.before[cell] !== this.vm.state.board[cell] ? this.captureOpacity : 1;
  }
  pieceText(piece: number): string {
    if (piece === 0) { return ''; }
    const type: number = piece % 10;
    return this.gameId === 'chess' ? ['', '♚', '♛', '♜', '♝', '♞', '♟'][type] :
      (piece > 10 ? ['', '將', '士', '象', '馬', '車', '砲', '卒'] : ['', '帥', '仕', '相', '馬', '車', '炮', '兵'])[type];
  }
  pieceArt(piece: number): Resource {
    return piece === 0 ? $r('app.media.exp_empty') : this.gameId === 'chess' ? ExpansionArt.chess(piece) : $r('app.media.exp_chip');
  }
  tapChessSquare(index: number): void {
    const from: number = this.vm.state.selected;
    const isWhitePromo: boolean = from >= 0 && this.vm.state.board[from] === 6 && index < 8;
    const isBlackPromo: boolean = from >= 0 && this.vm.state.variant === 1 && this.vm.state.board[from] === 16 && index >= 56;
    if ((isWhitePromo || isBlackPromo) && this.vm.legalTargets.includes(index)) {
      this.promotionTarget = index; this.promotionOpen = true; return;
    }
    this.vm.tap(index);
  }
  @Builder
  CapturedTray(label: Resource, pieces: number[], trayId: string) {
    Row({ space: SpacingTokens.xs }) {
      Text(label).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textSecondary)
      if (pieces.length === 0) {
        Text('—').fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary)
      } else {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          ForEach(pieces, (piece: number, idx: number) => {
            if (this.gameId === 'chess') {
              Image(ExpansionArt.chess(piece)).width(18).height(18).objectFit(ImageFit.Contain)
                .margin({ right: 2 })
            } else {
              Text(this.pieceText(piece)).fontSize(FontTokens.sizeCaption).fontWeight(FontWeight.Bold)
                .fontColor(piece > 10 ? $r('app.color.xiangqi_black_ink') : $r('app.color.xiangqi_red_ink'))
                .padding({ left: 3, right: 3 }).margin({ right: 2 })
                .backgroundColor(SemanticColors.surfaceHover).borderRadius(RadiusTokens.xs)
            }
          }, (piece: number, idx: number) => idx + ':' + piece)
        }.layoutWeight(1)
      }
    }.width('100%').padding({ left: SpacingTokens.sm, right: SpacingTokens.sm, top: SpacingTokens.xs, bottom: SpacingTokens.xs })
      .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.sm).id(trayId)
  }
  @Builder
  Promotions() {
    Column({ space: SpacingTokens.base }) {
      Text($r('app.string.expansion_promotion')).fontWeight(FontWeight.Bold).fontColor(SemanticColors.textPrimary)
      Row({ space: SpacingTokens.sm }) {
        ForEach(range(4), (choice: number) => {
          Column() { GameArtTile({ image: ExpansionArt.chess((this.vm.state.variant === 1 ? 10 : 0) + choice + 2), description: ['♛', '♜', '♝', '♞'][choice],
            selected: this.vm.state.data[ChessDataIndex.Promotion] === choice + 2, onTap: () => {
              this.vm.choose(choice);
              if (this.promotionTarget >= 0) { this.vm.tap(this.promotionTarget); }
              this.promotionTarget = -1; this.promotionOpen = false;
            } }) }.layoutWeight(1).height(56).id('chess-promote-' + (choice + 2))
        }, (choice: number) => choice.toString())
      }.width('100%')
    }.width('100%').padding(SpacingTokens.xl)
  }
  @Builder
  XiangqiPoint(index: number) {
    Button() {
      Stack() {
        if (this.displayPiece(index) > 0) {
          Image(this.pieceArt(this.displayPiece(index))).width('100%').height('100%').objectFit(ImageFit.Contain)
          Text(this.pieceText(this.displayPiece(index))).fontSize(Math.max(13, this.cellSize() * 0.53)).fontWeight(FontWeight.Bold)
            .fontColor(this.displayPiece(index) > 10 ? $r('app.color.xiangqi_black_ink') : $r('app.color.xiangqi_red_ink'))
        }
        if (this.vm.state.selected === index || (this.vm.legalTargets.includes(index) && this.displayPiece(index) > 0)) {
          Column().width('94%').aspectRatio(1).borderRadius(RadiusTokens.full).border({ width: 2, color: SemanticColors.primary })
        } else if (this.vm.legalTargets.includes(index)) {
          Column().width('24%').aspectRatio(1).borderRadius(RadiusTokens.full).backgroundColor(SemanticColors.primary).id('xiangqi-legal-' + index)
        }
      }.width('100%').height('100%').opacity(this.cellOpacity(index))
    }.type(ButtonType.Normal).width('100%').height('100%').padding(0).backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.expansion_cell', Math.floor(index / 9) + 1, index % 9 + 1, this.pieceText(this.vm.state.board[index])))
      .onClick(() => { this.vm.tap(index); })
  }
  @Builder
  MovingPiece(piece: number) {
    Stack() {
      Image(this.pieceArt(piece)).width('100%').height('100%').objectFit(ImageFit.Fill)
      if (this.gameId === 'xiangqi') {
        Text(this.pieceText(piece)).fontSize(FontTokens.sizeBodyLarge).fontWeight(FontWeight.Medium)
          .fontColor(piece > 10 ? $r('app.color.xiangqi_black_ink') : $r('app.color.xiangqi_red_ink')).textAlign(TextAlign.Center)
      }
    }.width('100%').height('100%').renderGroup(true).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
  isCheckedKing(cell: number): boolean {
    if (!this.vm.chessInCheck || this.vm.state.outcome !== 0) { return false; }
    const targetKing: number = this.vm.state.cursor === 0 ? 1 : 11;
    return this.displayPiece(cell) === targetKing;
  }
  isLastMoveCell(cell: number): boolean {
    return cell === this.vm.chessLastFrom || cell === this.vm.chessLastTo;
  }
  build() {
    Column({ space: SpacingTokens.sm }) {
      if (this.vm.chessInCheck && this.vm.state.outcome === 0) {
        Text($r('app.string.chess_in_check'))
          .id('chess-check-banner')
          .fontSize(FontTokens.sizeBody)
          .fontWeight(FontWeight.Bold)
          .fontColor(SemanticColors.errorText)
          .padding({ left: SpacingTokens.md, right: SpacingTokens.md, top: SpacingTokens.xs, bottom: SpacingTokens.xs })
          .backgroundColor(SemanticColors.surface)
          .border({ width: 1, color: SemanticColors.errorText })
          .borderRadius(RadiusTokens.full)
      }
      this.CapturedTray($r('app.string.chess_captured_opponent'), this.vm.chessCapturedByComputer, 'chess-captured-top')
      Stack() {
        Stack({ alignContent: Alignment.TopStart }) {
          if (this.gameId === 'xiangqi') {
            Image($r('app.media.exp_xiangqi_lines')).width('100%').height('100%').objectFit(ImageFit.Fill).hitTestBehavior(HitTestMode.None)
            Row() {
              Text($r('app.string.xiangqi_chu_river')).layoutWeight(1).textAlign(TextAlign.Center).fontColor($r('app.color.xiangqi_line_ink')).fontSize(FontTokens.sizeCaption)
              Text($r('app.string.xiangqi_han_border')).layoutWeight(1).textAlign(TextAlign.Center).fontColor($r('app.color.xiangqi_line_ink')).fontSize(FontTokens.sizeCaption)
            }.width('100%').height(this.boardHeight / 10).translate({ y: this.boardHeight * 0.45 }).hitTestBehavior(HitTestMode.None)
          }
          Column({ space: this.gap }) {
            ForEach(range(this.vm.state.rows), (row: number) => {
              Row({ space: this.gap }) {
                ForEach(range(this.vm.state.cols), (col: number) => {
                  Column() {
                    if (this.gameId === 'xiangqi') {
                      this.XiangqiPoint(this.logicalCell(row, col))
                    } else {
                      GameArtTile({ image: this.pieceArt(this.displayPiece(this.logicalCell(row, col))),
                      label: '',
                      textColor: this.displayPiece(this.logicalCell(row, col)) > 10 ? SemanticColors.textPrimary : SemanticColors.error,
                      selected: this.vm.state.selected === this.logicalCell(row, col),
                      description: $r('app.string.expansion_cell', Math.floor(this.logicalCell(row, col) / 8) + 1, this.logicalCell(row, col) % 8 + 1, this.pieceText(this.vm.state.board[this.logicalCell(row, col)])),
                      onTap: () => { this.tapChessSquare(this.logicalCell(row, col)); } })
                      .id('chess-piece-' + this.logicalCell(row, col) + '-' + this.displayPiece(this.logicalCell(row, col)))
                      .opacity(this.cellOpacity(this.logicalCell(row, col)))
                    }
                  }.layoutWeight(1).height('100%').padding(0)
                    .backgroundColor(this.gameId === 'xiangqi' ?
                      (this.isLastMoveCell(this.logicalCell(row, col)) ? SemanticColors.primaryLight : Color.Transparent) :
                      this.vm.legalTargets.includes(this.logicalCell(row, col)) ? SemanticColors.primaryLight :
                        this.isLastMoveCell(this.logicalCell(row, col)) ? SemanticColors.selectionSurface :
                        (Math.floor(this.logicalCell(row, col) / 8) + this.logicalCell(row, col) % 8) % 2 === 0 ? $r('app.color.chess_square_maple') : $r('app.color.chess_square_walnut'))
                    .border({
                      width: this.isCheckedKing(this.logicalCell(row, col)) ? 2.5 :
                        (this.gameId !== 'xiangqi' && this.vm.state.selected === this.logicalCell(row, col) ? 2 : 0),
                      color: this.isCheckedKing(this.logicalCell(row, col)) ? SemanticColors.errorText : SemanticColors.primary
                    })
                    .id('chess-cell-' + this.logicalCell(row, col).toString())
                }, (col: number) => col.toString())
              }.width('100%').layoutWeight(1)
            }, (row: number) => row.toString())
          }.width('100%').height('100%')
          if (this.active) {
            ForEach(this.moving, (move: ChessPieceMove) => {
              Column() { this.MovingPiece(move.piece) }
                .width(this.cellSize()).height(this.cellHeight()).renderGroup(true)
                .scale({ x: this.pieceScale, y: this.pieceScale })
                .translate({ x: this.moveOffset(move, true), y: this.moveOffset(move, false) })
                .hitTestBehavior(HitTestMode.None).accessibilityLevel('no').id('chess-moving-' + move.from.toString())
            }, (move: ChessPieceMove) => this.moveSerial.toString() + ':' + move.from.toString())
          }
        }.width('100%').height('100%').onAreaChange((oldArea: Area, area: Area) => { this.measure(area); })
      }.width('100%').aspectRatio(this.vm.state.cols / this.vm.state.rows).padding(SpacingTokens.xs)
        .backgroundColor(SemanticColors.border)
        .backgroundImage(this.gameId === 'chess' ? ExpansionArt.board(this.gameId) : '')
        .backgroundImageSize({ width: '100%', height: '100%' }).borderRadius(RadiusTokens.sm).id('chess-board')
      this.CapturedTray($r('app.string.chess_captured_you'), this.vm.chessCapturedByHuman, 'chess-captured-bottom')
      if (this.gameId === 'chess') {
        Button($r('app.string.chess_promotion_choice', ['♛', '♜', '♝', '♞'][this.vm.state.data[ChessDataIndex.Promotion] - 2]),
          { buttonStyle: ButtonStyleMode.TEXTUAL }).id('chess-promotion-open').fontSize(FontTokens.sizeBody)
          .onClick(() => { this.promotionTarget = -1; this.promotionOpen = true; })
          .bindSheet($$this.promotionOpen, this.Promotions, { height: SheetSize.FIT_CONTENT, preferType: SheetType.BOTTOM,
            showClose: true, onDisappear: () => { this.promotionOpen = false; this.promotionTarget = -1; } })
      }
    }.width('100%').hitTestBehavior(this.vm.chessAnimating || this.vm.computerThinking || this.vm.state.outcome !== 0 ? HitTestMode.None : HitTestMode.Default)
  }
}
