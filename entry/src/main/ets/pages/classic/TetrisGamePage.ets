import { PageDestination } from '../../components/PageDestination';
import { GameSessionTransfer } from '../../common/GameSessionTransfer';
import { LocalGameSave } from '../../common/LocalGameSave';
/**
 * 俄罗斯方块 —— View 层（纯展示与组装）
 *
 * 只持有 @Local viewModel，读取其 @Trace 状态、转发操作；不 import Model 类型。
 * 规则见 model/game/TetrisModel.ets，状态编排见 viewmodel/TetrisViewModel.ets。
 */
import { SemanticColors, RadiusTokens, FontTokens, ShadowTokens, SpacingTokens } from '../../common/DesignTokens';
import { GameHeader } from '../../components/GameHeader';
import { GameDifficulty, GameStatus } from '../../common/GameConstants';
import { SafeAreaInsets, SafeAreaState } from '../../common/SafeAreaInsets';
import { GameResultDialog } from '../../components/GameResultDialog';
import { ExitConfirmDialog } from '../../components/ExitConfirmDialog';
import { widgetLaunch } from '../../widgets/WidgetLaunch';
import { ScreenUtils } from '../../common/ScreenUtils';
import { range } from '../../common/Range';
import { GameLifecycleBus } from '../../common/GameLifecycleBus';
import { GameKeyAction, mapGameKey } from '../../common/GameKeyMapper';
import { TetrisViewModel } from '../../viewmodel/TetrisViewModel';

const COLS = 10;
const ROWS = 20;
const SHAPE_NAMES: string[] = ['I', 'O', 'T', 'S', 'Z', 'L', 'J'];

/**
 * 方块配色。UI 常量收编为资源；深色模式在 dark/element/color.json 提供提亮版本。
 * 与 Model 的 SHAPES 索引一一对应（SHAPES[idx] ↔ SHAPE_COLORS[idx]）。
 */
const SHAPE_COLORS: ResourceColor[] = [
  $r('app.color.shape_1'),
  $r('app.color.shape_2'),
  $r('app.color.shape_3'),
  $r('app.color.shape_4'),
  $r('app.color.shape_5'),
  $r('app.color.shape_6'),
  $r('app.color.shape_7')
];

@ComponentV2
export struct TetrisGamePage {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Local safeArea: SafeAreaState = SafeAreaInsets.state;
  @Local viewModel: TetrisViewModel = new TetrisViewModel();
  @Local cell: number = 18;
  private rowIdx: number[] = range(ROWS);
  private colIdx: number[] = range(COLS);

  @Monitor('viewModel.status', 'viewModel.confirmExit', 'viewModel.resumePending')
  playTimeStateChanged(): void { GameLifecycleBus.updatePlayTime(this.viewModel); }

  aboutToAppear(): void {
    const byWidth: number = ScreenUtils.calcCell(COLS, 560, 16, 1);
    const byHeight: number = Math.floor((ScreenUtils.windowHeightVp() - 340) / ROWS);
    this.cell = Math.max(1, Math.min(byWidth, byHeight));
    GameLifecycleBus.attach(this.viewModel);
    const continued: boolean = GameSessionTransfer.restore(this.viewModel);
    if (continued || this.viewModel.offerSavedGame()) {
      if (widgetLaunch.takeResume('tetris')) { this.viewModel.continueSavedGame(); }
    } else {
      widgetLaunch.takeResume('tetris');
      this.viewModel.startGame();
    }
    this.playTimeStateChanged();
  }

  /** 棋盘必须同时适配可用宽度和页头、操作键之外的实际高度。 */
  updateCell(area: Area): void {
    const width: number = parseFloat(area.width as string);
    const height: number = parseFloat(area.height as string);
    if (isNaN(width) || isNaN(height) || width < 100 || height < 100) { return; }
    const byWidth: number = Math.floor((Math.min(width, 560) - 16) / COLS);
    const byHeight: number = Math.floor((height - 4) / ROWS);
    const next: number = Math.max(1, Math.min(byWidth, byHeight));
    if (next !== this.cell) { this.cell = next; }
  }

  aboutToDisappear(): void {
    GameLifecycleBus.detach(this.viewModel);
    this.viewModel.dispose();
  }

  /** 返回请求统一入口：进行中弹确认，其余直接返回 */
  requestExit(): void {
    if (this.viewModel.requestBack()) {
      return;
    }
    this.pathStack.pop();
  }

  getCellColor(r: number, c: number): ResourceColor {
    const mark = this.viewModel.cells[r * COLS + c].mark;
    if (mark !== 0) { return SHAPE_COLORS[mark - 1]; }
    return Color.Transparent;
  }

  handleKeyEvent(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down) { return false; }
    const action: GameKeyAction = mapGameKey(event.keyCode);
    if (action === GameKeyAction.LEFT) { this.viewModel.moveLeft(); return true; }
    if (action === GameKeyAction.RIGHT) { this.viewModel.moveRight(); return true; }
    if (action === GameKeyAction.DOWN) { this.viewModel.softDrop(); return true; }
    if (action === GameKeyAction.UP || action === GameKeyAction.ROTATE_CW) { this.viewModel.rotateBlock(); return true; }
    if (action === GameKeyAction.UNDO) { this.viewModel.rotateCounterClockwise(); return true; }
    if (action === GameKeyAction.CONFIRM) { this.viewModel.hardDrop(); return true; }
    if (action === GameKeyAction.HOLD) { this.viewModel.holdPiece(); return true; }
    if (action === GameKeyAction.PAUSE) { this.viewModel.togglePause(); return true; }
    return false;
  }

  @Styles
  pressedFeedback() {
    .opacity(0.72)
    .scale({ x: 0.96, y: 0.96 })
  }

  @Builder
  PageHeader() {
    GameHeader({ gameId: 'tetris', pathStack: this.pathStack, hasProgress: (): boolean => this.viewModel.hasProgress(), gameTitle: $r('app.string.game_tetris_name'), // 得分/最高分已由下方大字指标卡展示，关闭标题栏的小字重复显示
          showScore: false,
          isPaused: this.viewModel.status === GameStatus.PAUSED,
          difficulty: this.viewModel.difficulty,
          onDifficultyChange: (d: GameDifficulty) => { this.viewModel.changeDifficulty(d); },
          onBack: () => { this.requestExit(); },
          onPauseToggle: () => { this.viewModel.togglePause(); },
          onRestart: () => { this.viewModel.startGame(); } })
  }

  @Builder
  PageContent() {
    Stack() {
      Column().width('100%').height('100%')
        .linearGradient({ angle: 180, colors: [[SemanticColors.gradientScreen[0], 0], [SemanticColors.gradientScreen[1], 0.5], [SemanticColors.gradientScreen[2], 1]] })

      Column() {


        Row({ space: SpacingTokens.sm }) {
          Button() {
            Column({ space: SpacingTokens.xs }) {
              Text($r('app.string.tetris_hold'))
                .fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textSecondary)
              Column() {
                ForEach([0, 1], (row: number) => {
                  Row() {
                    ForEach([0, 1, 2, 3], (col: number) => {
                      Column().width(10).height(10)
                        .backgroundColor(this.viewModel.holdPreviewFilled(row, col) ? SHAPE_COLORS[this.viewModel.holdIndex] : Color.Transparent)
                        .borderRadius(2)
                    }, (col: number) => col.toString())
                  }
                }, (row: number) => row.toString())
              }.opacity(this.viewModel.holdUsed ? 0.45 : 1)
            }
          }.type(ButtonType.Normal).id('tetris-hold').layoutWeight(1).padding(SpacingTokens.sm)
            .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg)
            .onClick(() => { this.viewModel.holdPiece(); })

          Column() {
            Text($r('app.string.level_label')).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary)
            Text('' + this.viewModel.level).fontSize(FontTokens.sizeHeadline).fontWeight(FontTokens.weightBold).fontColor(SemanticColors.warningText)
          }.layoutWeight(1).padding(8).backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg)
          .alignItems(HorizontalAlign.Center)

          Column() {
            Text($r('app.string.score_label')).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary)
            Text('' + this.viewModel.score).fontSize(FontTokens.sizeHeadline).fontWeight(FontTokens.weightBold).fontColor(SemanticColors.accent)
          }.layoutWeight(1).padding(8).backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg)
          .alignItems(HorizontalAlign.Center)

          Column({ space: SpacingTokens.xs }) {
            Text($r('app.string.tetris_next_piece', SHAPE_NAMES[this.viewModel.nextIndex] ?? ''))
              .fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textSecondary).id('tetris-next')
            Column() {
              ForEach([0, 1], (row: number) => {
                Row() {
                  ForEach([0, 1, 2, 3], (col: number) => {
                    Column().width(10).height(10)
                      .backgroundColor(this.viewModel.previewFilled(row, col) ? SHAPE_COLORS[this.viewModel.nextIndex] : Color.Transparent)
                      .borderRadius(2)
                  }, (col: number) => col.toString())
                }
              }, (row: number) => row.toString())
            }
          }.layoutWeight(1).padding(SpacingTokens.sm).backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg)
        }.margin({ top: 12, bottom: 12, left: SpacingTokens.base, right: SpacingTokens.base })

        Row() {
          Column() {
            ForEach(this.rowIdx, (row: number) => {
              Row() {
                ForEach(this.colIdx, (col: number) => {
                  Stack() {
                    if (this.viewModel.cells[row * COLS + col].mark !== 0) {
                      Image($r('app.media.play_tetris_gloss'))
                        .width(this.cell).height(this.cell).objectFit(ImageFit.Fill)
                    } else if (this.viewModel.cells[row * COLS + col].ghost) {
                      Column().width('88%').height('88%').borderRadius(RadiusTokens.xs)
                        .border({ width: 1.5, color: SemanticColors.primary })
                        .backgroundColor(SemanticColors.primaryLight).opacity(0.45)
                    }
                  }.width(this.cell).height(this.cell)
                    .backgroundColor(this.getCellColor(row, col))
                    .border({ width: $r('app.float.play_grid_line_width'), color: $r('app.color.play_piece_border') })
                    .borderRadius(RadiusTokens.xs)
                }, (col: number) => col.toString())
              }
            }, (row: number) => row.toString())
          }.width(this.cell * COLS).height(this.cell * ROWS).renderGroup(true)
          .accessibilityGroup(true)
          .accessibilityText($r('app.string.a11y_tetris_board', this.viewModel.score, this.viewModel.level,
            (this.viewModel.piece?.y ?? -1) + 1, (this.viewModel.piece?.x ?? -1) + 1))
          .borderRadius(RadiusTokens.md)
          .backgroundColor($r('app.color.play_board_background'))
          .backgroundImage($r('app.media.play_tetris_board'))
          .backgroundImageSize({ width: '100%', height: '100%' })
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
          .onAreaChange((oldValue: Area, newValue: Area) => { this.updateCell(newValue); })

        Column({ space: SpacingTokens.sm }) {
          Row({ space: SpacingTokens.sm }) {
            Button() {
              SymbolGlyph($r('sys.symbol.arrow_left'))
                .fontSize(18).fontColor([SemanticColors.textPrimary])
            }
            .layoutWeight(1).height(48).backgroundColor(SemanticColors.surface)
            .borderRadius(RadiusTokens.base).stateStyles({ pressed: this.pressedFeedback })
            .accessibilityText($r('app.string.a11y_direction_left')).onClick(() => this.viewModel.moveLeft())
            Button() {
              SymbolGlyph($r('sys.symbol.arrow_counterclockwise'))
                .fontSize(18).fontColor([SemanticColors.textPrimary])
            }
            .layoutWeight(1).height(48).backgroundColor(SemanticColors.surface)
            .borderRadius(RadiusTokens.base).stateStyles({ pressed: this.pressedFeedback })
            .id('tetris-rotate-ccw').accessibilityText($r('app.string.tetris_rotate_ccw')).onClick(() => this.viewModel.rotateCounterClockwise())
            Button() {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(18).fontColor([SemanticColors.textPrimary])
            }
            .layoutWeight(1).height(48).backgroundColor(SemanticColors.surface)
            .borderRadius(RadiusTokens.base).stateStyles({ pressed: this.pressedFeedback })
            .id('tetris-rotate').accessibilityText($r('app.string.a11y_tetris_rotate')).onClick(() => this.viewModel.rotateBlock())
            Button() {
              SymbolGlyph($r('sys.symbol.arrow_right'))
                .fontSize(18).fontColor([SemanticColors.textPrimary])
            }
            .layoutWeight(1).height(48).backgroundColor(SemanticColors.surface)
            .borderRadius(RadiusTokens.base).stateStyles({ pressed: this.pressedFeedback })
            .accessibilityText($r('app.string.a11y_direction_right')).onClick(() => this.viewModel.moveRight())
          }
          .width('100%').padding({ left: SpacingTokens.base, right: SpacingTokens.base })
          Row({ space: SpacingTokens.sm }) {
            Button() {
              Row({ space: SpacingTokens.xs }) {
                SymbolGlyph($r('sys.symbol.chevron_down'))
                  .fontSize(16).fontColor([SemanticColors.textPrimary])
                Text($r('app.string.tetris_soft_drop'))
                  .fontFamily(FontTokens.family)
                  .fontSize(FontTokens.sizeBody).fontColor(SemanticColors.textPrimary)
              }
            }
            .layoutWeight(1).height(48).backgroundColor(SemanticColors.surface)
            .id('tetris-soft-drop').borderRadius(RadiusTokens.full).stateStyles({ pressed: this.pressedFeedback })
            .onClick(() => this.viewModel.softDrop())
            Button() {
              Row({ space: SpacingTokens.xs }) {
                SymbolGlyph($r('sys.symbol.arrow_down'))
                  .fontSize(16).fontColor([SemanticColors.textOnPrimary])
                Text($r('app.string.game_tetris_drop'))
                  .fontFamily(FontTokens.family)
                  .fontSize(FontTokens.sizeBody).fontColor(SemanticColors.textOnPrimary)
              }
            }
            .layoutWeight(2).height(48).backgroundColor(SemanticColors.primary)
            .id('tetris-drop').borderRadius(RadiusTokens.full).stateStyles({ pressed: this.pressedFeedback })
            .onClick(() => this.viewModel.hardDrop())
          }.width('100%').padding({ left: SpacingTokens.base, right: SpacingTokens.base })
        }.padding({ bottom: SpacingTokens.lg })
      }.width('100%').height('100%').padding({ bottom: this.safeArea.bottom })

      if (this.viewModel.resumePending) {
        ExitConfirmDialog({
          title: $r('app.string.save_resume_title'),
          description: $r('app.string.save_resume_desc'),
          confirmText: $r('app.string.save_continue'),
          cancelText: $r('app.string.save_new_game'),
          onConfirm: () => { this.viewModel.continueSavedGame(); this.playTimeStateChanged(); },
          onCancel: () => { this.viewModel.startGame(); }
        })
      }

            if (this.viewModel.status === GameStatus.OVER && !this.viewModel.resumePending) {
        GameResultDialog({ shareGameId: 'tetris',
          symbol: $r('sys.symbol.star_fill'),
          symbolColor: SemanticColors.warning,
          title: $r('app.string.result_game_over'),
          detail: $r('app.string.result_detail_score_format', this.viewModel.score),
          detailColor: SemanticColors.accent,
          showDetail: true,
          primaryText: $r('app.string.result_play_again'),
          onPrimary: () => { this.viewModel.startGame(); },
          secondaryText: $r('app.string.action_back'),
          showSecondary: true,
          onSecondary: () => { this.pathStack.pop(); }
        })
      }

      if (this.viewModel.confirmExit) {
        ExitConfirmDialog({
          description: LocalGameSave.exitDescription('tetris', false, this.viewModel.willSaveOnExit()),
          onConfirm: () => { this.pathStack.pop(); },
          onCancel: () => { this.viewModel.dismissExitConfirm(); }
        })
      }
    }.width('100%').height('100%')
      .focusable(true).defaultFocus(true)
      .onKeyEvent((event: KeyEvent): boolean => { return this.handleKeyEvent(event); })
  }

  build() {
    PageDestination({ gameId: 'tetris', header: () => { this.PageHeader(); }, content: () => { this.PageContent(); } })
  }
}
