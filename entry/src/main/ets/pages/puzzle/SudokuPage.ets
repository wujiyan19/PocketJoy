import { PageDestination } from '../../components/PageDestination';
import { resolveString } from '../../common/I18nUtils';
import { GameSessionTransfer } from '../../common/GameSessionTransfer';
import { widgetLaunch } from '../../widgets/WidgetLaunch';
import { DailyChallengeSpec, dailyChallengeSession } from '../../common/DailyChallenge';
import { LocalGameSave } from '../../common/LocalGameSave';
/**
 * 数独 —— View 层（展示与组装，含双指缩放）
 *
 * 只持有 @Local viewModel，读取其 @Trace 状态、转发操作；不 import Model 类型。
 * 缩放/偏移是纯 UI 状态，留在本层。
 * 规则见 model/game/SudokuModel.ets，状态编排见 viewmodel/SudokuViewModel.ets。
 */
import { SemanticColors, RadiusTokens, FontTokens, ShadowTokens, SpacingTokens } from '../../common/DesignTokens';
import { GameHeader } from '../../components/GameHeader';
import { GameDifficulty, GameStatus } from '../../common/GameConstants';
import { SafeAreaInsets, SafeAreaState } from '../../common/SafeAreaInsets';
import { GameResultDialog } from '../../components/GameResultDialog';
import { ExitConfirmDialog } from '../../components/ExitConfirmDialog';
import { GameLifecycleBus } from '../../common/GameLifecycleBus';
import { ScreenUtils } from '../../common/ScreenUtils';
import { range } from '../../common/Range';
import { GameKeyAction, mapDigitKey, mapGameKey } from '../../common/GameKeyMapper';
import { SudokuViewModel } from '../../viewmodel/SudokuViewModel';

@ComponentV2
export struct SudokuPage {
  @Local hintExpanded: boolean = false;
  @Param pathStack: NavPathStack = new NavPathStack();
  @Local safeArea: SafeAreaState = SafeAreaInsets.state;
  @Local viewModel: SudokuViewModel = new SudokuViewModel();
  @Local scaleFactor: number = 1;
  @Local translateX: number = 0;
  @Local translateY: number = 0;
  @Local boardPixelSize: number = 302;
  // 无障碍描述预解析缓存
  @Local a11yFixed: string = '';
  @Local a11yConflict: string = '';
  @Local a11yBlank: string = '';
  @Local a11yNumberFormat: string = '';
  @Local a11yRowColFormat: string = '';
  private idx9: number[] = range(9);
  private startScale: number = 1;
  private startOffsetX: number = 0;
  private startOffsetY: number = 0;

  @Monitor('viewModel.status', 'viewModel.confirmExit', 'viewModel.isGenerating', 'viewModel.generationFailed', 'viewModel.resumePending')
  playTimeStateChanged(): void { GameLifecycleBus.updatePlayTime(this.viewModel); }

  aboutToAppear(): void {
    this.boardPixelSize = ScreenUtils.calcCell(9, 520, 24, 28) * 9 + 8;
    const daily: DailyChallengeSpec | null = dailyChallengeSession.take('sudoku');
    if (daily !== null) {
      this.viewModel.startDailyChallengeAsync(daily);
    } else {
      const continued: boolean = GameSessionTransfer.restore(this.viewModel);
      if (continued) { this.viewModel.saveCurrentGame(); }
      else if (!this.viewModel.offerSavedGame()) { this.viewModel.newGameAsync(); }
      if (widgetLaunch.takeResume('sudoku')) { this.viewModel.continueSavedGame(); }
    }
    // 预解析无障碍描述字符串
    const context = this.getUIContext().getHostContext();
    if (context) {
      this.a11yFixed = resolveString($r('app.string.a11y_sudoku_fixed'), context);
      this.a11yConflict = resolveString($r('app.string.a11y_sudoku_conflict'), context);
      this.a11yBlank = resolveString($r('app.string.a11y_sudoku_blank'), context);
      this.a11yNumberFormat = resolveString($r('app.string.a11y_sudoku_number_format'), context);
      this.a11yRowColFormat = resolveString($r('app.string.a11y_mine_row_col_format'), context);
    }
    GameLifecycleBus.attach(this.viewModel);
    this.playTimeStateChanged();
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

  getCellSize(): number {
    return (this.boardPixelSize - 8) / 9;
  }

  getNumberColor(row: number, col: number): ResourceColor {
    const idx: number = row * 9 + col;
    if (this.viewModel.liveConflicts[idx] || this.viewModel.fullBoardConflicts[idx]) { return SemanticColors.errorText; }
    if (this.viewModel.isFixed(row, col)) { return $r('app.color.play_fixed_digit'); }
    return $r('app.color.play_piece_text');
  }

  getNumberWeight(row: number, col: number): FontWeight {
    if (this.viewModel.isFixed(row, col)) { return FontWeight.Bold; }
    return FontWeight.Regular;
  }

  getCellBg(row: number, col: number): ResourceColor {
    if (this.viewModel.selectedRow === row && this.viewModel.selectedCol === col) { return $r('app.color.play_selection_background'); }
    const r: number = this.viewModel.selectedRow;
    const c: number = this.viewModel.selectedCol;
    if (r >= 0 && c >= 0) {
      const value: number = this.viewModel.cellValue(r, c);
      if (value > 0 && value === this.viewModel.cellValue(row, col)) { return $r('app.color.sudoku_matching_digit'); }
      if (r === row || c === col || (Math.floor(row / 3) === Math.floor(r / 3) && Math.floor(col / 3) === Math.floor(c / 3))) {
        return $r('app.color.sudoku_related_cells');
      }
    }
    return Color.Transparent;
  }

  getCellBorderWidth(row: number, col: number): EdgeWidths {
    return {
      top: row % 3 === 0 ? 2.5 : 0.5,
      left: col % 3 === 0 ? 2.5 : 0.5,
      right: col === 8 ? 2.5 : 0,
      bottom: row === 8 ? 2.5 : 0
    };
  }

  /** 无障碍描述：行/列 + 是否题面固定格 + 当前数字 */
  cellA11y(row: number, col: number): string {
    const pos = this.a11yRowColFormat.replace('%1$d', (row + 1).toString()).replace('%2$d', (col + 1).toString());
    const v = this.viewModel.cellValue(row, col);
    const fixed = this.viewModel.isFixed(row, col) ? this.a11yFixed : '';
    const conflict = this.viewModel.fullBoardConflicts[row * 9 + col] ? this.a11yConflict : '';
    return v > 0 ? pos + this.a11yNumberFormat.replace('%1$d', v.toString()) + fixed + conflict : pos + this.a11yBlank + fixed;
  }

  handleKeyEvent(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down) { return false; }
    const digit: number = mapDigitKey(event.keyCode);
    if (digit > 0) {
      this.viewModel.setNumber(digit);
      return true;
    }
    const action: GameKeyAction = mapGameKey(event.keyCode);
    if (action === GameKeyAction.UP || action === GameKeyAction.DOWN ||
      action === GameKeyAction.LEFT || action === GameKeyAction.RIGHT) {
      let r: number = this.viewModel.selectedRow >= 0 ? this.viewModel.selectedRow : 0;
      let c: number = this.viewModel.selectedCol >= 0 ? this.viewModel.selectedCol : 0;
      if (action === GameKeyAction.UP) { r = (r + 8) % 9; }
      else if (action === GameKeyAction.DOWN) { r = (r + 1) % 9; }
      else if (action === GameKeyAction.LEFT) { c = (c + 8) % 9; }
      else { c = (c + 1) % 9; }
      this.viewModel.selectCell(r, c);
      return true;
    }
    if (action === GameKeyAction.ERASE) { this.viewModel.erase(); return true; }
    if (action === GameKeyAction.NOTE_TOGGLE) { this.viewModel.toggleNoteMode(); return true; }
    if (action === GameKeyAction.UNDO) { this.viewModel.undo(); return true; }
    return false;
  }

  @Styles
  pressedFeedback() {
    .opacity(0.72)
    .scale({ x: 0.96, y: 0.96 })
  }

  @Builder
  PageHeader() {
    GameHeader({ gameId: 'sudoku', pathStack: this.pathStack, hasProgress: (): boolean => this.viewModel.hasProgress(),
          gameTitle: $r('app.string.game_sudoku_name'),
          showScore: false,
          showPause: false,
          subtitle: $r('app.string.game_sudoku_subtitle'),
          difficulty: this.viewModel.difficulty,
          dailyChallengeLocked: this.viewModel.dailyChallengeDate.length > 0,
          onDifficultyChange: (d: GameDifficulty) => { this.viewModel.changeDifficulty(d); },
          onBack: () => { this.requestExit(); },
          onPauseToggle: () => {},
          onRestart: () => { this.viewModel.restartGame(); },
          onNewGame: () => { this.viewModel.newGameAsync(); },
          enableNewGame: this.viewModel.dailyChallengeDate.length === 0
        })
  }

  @Builder
  PageContent() {
    Stack() {
      Column().width('100%').height('100%')
        .linearGradient({ angle: 180, colors: [[SemanticColors.gradientScreen[0], 0], [SemanticColors.gradientScreen[1], 0.5], [SemanticColors.gradientScreen[2], 1]] })

      Column() {
        if (this.viewModel.dailyChallengeDate.length > 0) {
          Text(this.viewModel.dailyChallengeCompleted
            ? $r('app.string.daily_challenge_pill_done', this.viewModel.dailyChallengeDate)
            : $r('app.string.daily_challenge_pill_win', this.viewModel.dailyChallengeDate))
            .fontSize(FontTokens.sizeCaption).fontWeight(FontWeight.Medium)
            .fontColor(this.viewModel.dailyChallengeCompleted ? SemanticColors.successText : SemanticColors.primary)
            .padding({ left: SpacingTokens.md, right: SpacingTokens.md, top: SpacingTokens.xs, bottom: SpacingTokens.xs })
            .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.full)
            .margin({ top: SpacingTokens.xs }).id('sudoku-daily-pill')
        }
        Button(this.hintExpanded ? (this.viewModel.logicRating === 0 ? $r('app.string.sudoku_rating_0') : this.viewModel.logicRating === 1 ?
          $r('app.string.sudoku_rating_1') : $r('app.string.sudoku_rating_2')) : $r('app.string.sudoku_hint_closed'),
          { buttonStyle: ButtonStyleMode.TEXTUAL }).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.primary)
          .id('sudoku-hint').onClick(() => { this.hintExpanded = !this.hintExpanded; })
        if (this.viewModel.saveRestoreFailed) {
          Text($r('app.string.save_restore_failed'))
            .fontSize(FontTokens.sizeBody).fontColor(SemanticColors.textSecondary)
            .padding(SpacingTokens.md).id('sudoku-save-error')
        }
        if (!this.viewModel.isGenerating && this.viewModel.fullBoardConflicts.includes(true)) {
          Text($r('app.string.sudoku_full_conflict')).fontSize(FontTokens.sizeBody)
            .fontColor(SemanticColors.errorText).id('sudoku-conflict-message')
        }
        // 外层容器：fill 空间、居中，供缩放容器摆放
        Column() {
          if (this.viewModel.isGenerating) {
            LoadingProgress().width(36).height(36).color(SemanticColors.primary)
            Text($r('app.string.sudoku_generating'))
              .fontSize(FontTokens.sizeBody).fontColor(SemanticColors.textSecondary)
          } else if (this.viewModel.generationFailed) {
            Text($r('app.string.sudoku_generation_failed'))
              .fontSize(FontTokens.sizeBody).fontColor(SemanticColors.textSecondary)
            Button($r('app.string.home_retry')).onClick(() => { this.viewModel.newGameAsync(); })
          } else {
            // 棋盘容器：缩放变换作用于此
            Column() {
              ForEach(this.idx9, (row: number) => {
                Row() {
                  ForEach(this.idx9, (col: number) => {
                    Stack() {
                      Image($r('app.media.play_sudoku_cell'))
                        .width(this.getCellSize()).height(this.getCellSize())
                        .objectFit(ImageFit.Fill)
                      if (this.viewModel.cellValue(row, col) > 0) {
                        Text('' + this.viewModel.cellValue(row, col)).fontSize(Math.max(14, this.getCellSize() * 0.5))
                          .fontColor(this.getNumberColor(row, col))
                          .decoration({ type: this.viewModel.liveConflicts[row * 9 + col] || this.viewModel.fullBoardConflicts[row * 9 + col] ?
                            TextDecorationType.Underline : TextDecorationType.None })
                          .fontWeight(this.getNumberWeight(row, col))
                      } else if ((this.viewModel.notes[row * 9 + col] ?? 0) > 0) {
                        Column() {
                          ForEach([0, 1, 2], (nr: number) => {
                            Row() {
                              ForEach([1, 2, 3], (nc: number) => {
                                Text(this.viewModel.hasNote(row, col, nr * 3 + nc) ? (nr * 3 + nc).toString() : '')
                                  .layoutWeight(1).textAlign(TextAlign.Center)
                                  .fontSize(Math.max(8, this.getCellSize() * 0.24))
                                  .fontColor(SemanticColors.textSecondary)
                              }, (nc: number) => nc.toString())
                            }.width('100%').layoutWeight(1)
                          }, (nr: number) => nr.toString())
                        }.width('92%').height('92%').hitTestBehavior(HitTestMode.None)
                      }
                    }.width(this.getCellSize()).height(this.getCellSize())
                    .backgroundColor(this.getCellBg(row, col))
                    .border({
                      width: this.getCellBorderWidth(row, col),
                      color: $r('app.color.sudoku_grid_edge')
                    })
                    .id('sudoku-cell-' + row + '-' + col).accessibilityText(this.cellA11y(row, col))
                    .stateStyles({ pressed: this.pressedFeedback }).onClick(() => { this.viewModel.selectCell(row, col); })
                  }, (col: number) => col.toString())
                }
              }, (row: number) => row.toString())
            }
            .backgroundImage($r('app.media.play_sudoku_board'))
            .backgroundImageSize({ width: '100%', height: '100%' })
            .scale({ x: this.scaleFactor, y: this.scaleFactor })
            .translate({ x: this.translateX, y: this.translateY })
            // 81 格随双指缩放/位移，整体缓存为一张位图，减少渲染批次（P2-1）
            .renderGroup(true)
            .gesture(
              GestureGroup(GestureMode.Parallel,
                PinchGesture({ fingers: 2 })
                  .onActionStart((event: GestureEvent) => {
                    this.startScale = this.scaleFactor;
                    this.startOffsetX = this.translateX;
                    this.startOffsetY = this.translateY;
                  })
                  .onActionUpdate((event: GestureEvent) => {
                    const newScale = Math.max(1, Math.min(3, this.startScale * event.scale));
                    const cx = event.pinchCenterX;
                    const cy = event.pinchCenterY;
                    const half = this.boardPixelSize / 2;
                    // 以 pinchCenter 为锚点计算偏移：保持触摸中心在视觉上不动
                    this.translateX = this.startOffsetX + (cx - half) * (this.startScale - newScale);
                    this.translateY = this.startOffsetY + (cy - half) * (this.startScale - newScale);
                    this.scaleFactor = newScale;
                  }),
                TapGesture({ count: 2 })
                  .onAction(() => {
                    // 双击重置缩放
                    this.scaleFactor = 1;
                    this.translateX = 0;
                    this.translateY = 0;
                  })
              )
            )
          }
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center).clip(true)
          .onAreaChange((oldValue: Area, newValue: Area) => {
            const width: number = parseFloat(newValue.width as string);
            const height: number = parseFloat(newValue.height as string);
            if (Number.isFinite(width) && Number.isFinite(height) && width > 0 && height > 0) {
              this.boardPixelSize = ScreenUtils.calcCellForArea(width, height, 9, 9, 520, 24, 8) * 9 + 8;
            }
          })

        Column({ space: SpacingTokens.sm }) {
          Row({ space: SpacingTokens.sm }) {
            Button() {
              Row({ space: SpacingTokens.xs }) {
                SymbolGlyph($r('sys.symbol.undo')).fontSize(FontTokens.sizeBody).fontColor([SemanticColors.textPrimary])
                Text($r('app.string.sudoku_undo')).fontSize(FontTokens.sizeBody).fontColor(SemanticColors.textPrimary)
              }
            }
            .id('sudoku-undo').layoutWeight(1).constraintSize({ minHeight: $r('app.float.home_action_min_height') })
            .enabled(!this.viewModel.isGenerating && !this.viewModel.generationFailed && !this.viewModel.resumePending && this.viewModel.canUndo)
            .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.base)
            .border({ width: 1, color: $r('app.color.sudoku_grid_edge') })
            .onClick(() => { this.viewModel.undo(); })

            Button() {
              Row({ space: SpacingTokens.xs }) {
                SymbolGlyph($r('sys.symbol.pencil_line')).fontSize(FontTokens.sizeBody)
                  .fontColor([this.viewModel.noteMode ? SemanticColors.textOnPrimary : SemanticColors.textPrimary])
                Text($r('app.string.sudoku_notes')).fontSize(FontTokens.sizeBody)
                  .fontColor(this.viewModel.noteMode ? SemanticColors.textOnPrimary : SemanticColors.textPrimary)
              }
            }
            .id('sudoku-note-mode').layoutWeight(1).constraintSize({ minHeight: $r('app.float.home_action_min_height') })
            .enabled(!this.viewModel.isGenerating && !this.viewModel.generationFailed && !this.viewModel.resumePending)
            .backgroundColor(this.viewModel.noteMode ? SemanticColors.primary : SemanticColors.surface)
            .borderRadius(RadiusTokens.base)
            .border({ width: 1, color: this.viewModel.noteMode ? SemanticColors.primary : $r('app.color.sudoku_grid_edge') })
            .onClick(() => { this.viewModel.toggleNoteMode(); })

            Button() {
              Row({ space: SpacingTokens.xs }) {
                SymbolGlyph($r('sys.symbol.lightbulb')).fontSize(FontTokens.sizeBody).fontColor([SemanticColors.primary])
                Text($r('app.string.sudoku_hint_fill')).fontSize(FontTokens.sizeBody).fontColor(SemanticColors.primary)
              }
            }
            .id('sudoku-hint-fill').layoutWeight(1).constraintSize({ minHeight: $r('app.float.home_action_min_height') })
            .enabled(!this.viewModel.isGenerating && !this.viewModel.generationFailed && !this.viewModel.resumePending)
            .backgroundColor(SemanticColors.selectionSurface).borderRadius(RadiusTokens.base)
            .border({ width: 1, color: $r('app.color.sudoku_grid_edge') })
            .onClick(() => { this.viewModel.useHint(); })
          }.width('100%')

          ForEach([0, 1], (row: number) => {
            Row({ space: SpacingTokens.sm }) {
              ForEach([1, 2, 3, 4, 5], (column: number) => {
                if (row * 5 + column <= 9) {
                  Button() {
                    Text((row * 5 + column).toString())
                      .fontFamily(FontTokens.family).fontSize($r('app.float.sudoku_key_font_size'))
                      .fontWeight(FontTokens.weightMedium).fontColor($r('app.color.play_piece_text'))
                  }
                  .id('sudoku-key-' + (row * 5 + column).toString())
                  .layoutWeight(1).constraintSize({ minHeight: $r('app.float.sudoku_key_min_size'), minWidth: $r('app.float.home_action_min_height') })
                  .enabled(!this.viewModel.isGenerating && !this.viewModel.generationFailed && !this.viewModel.resumePending)
                  .backgroundColor($r('app.color.play_cell_background')).borderRadius(RadiusTokens.base)
                  .border({ width: 1, color: $r('app.color.sudoku_grid_edge') })
                  .stateStyles({ pressed: this.pressedFeedback })
                  .onClick(() => { this.viewModel.setNumber(row * 5 + column); })
                } else {
                  Button() {
                    SymbolGlyph($r('sys.symbol.xmark')).fontSize(FontTokens.sizeBodyLarge).fontColor([SemanticColors.errorText])
                  }
                  .id('sudoku-key-erase').layoutWeight(1)
                  .constraintSize({ minHeight: $r('app.float.sudoku_key_min_size'), minWidth: $r('app.float.home_action_min_height') })
                  .enabled(!this.viewModel.isGenerating && !this.viewModel.generationFailed && !this.viewModel.resumePending)
                  .backgroundColor(SemanticColors.selectionSurface).borderRadius(RadiusTokens.base)
                  .border({ width: 1, color: $r('app.color.sudoku_grid_edge') })
                  .accessibilityText($r('app.string.sudoku_erase'))
                  .stateStyles({ pressed: this.pressedFeedback }).onClick(() => { this.viewModel.erase(); })
                }
              }, (column: number) => column.toString())
            }.width('100%')
          }, (row: number) => row.toString())
        }.width('100%').padding({ left: SpacingTokens.base, right: SpacingTokens.base, bottom: SpacingTokens.lg })
      }.width('100%').height('100%').padding({ bottom: this.safeArea.bottom })

      if (this.viewModel.resumePending) {
        ExitConfirmDialog({
          title: $r('app.string.save_resume_title'),
          description: $r('app.string.save_resume_desc'),
          confirmText: $r('app.string.save_continue'),
          cancelText: $r('app.string.save_new_game'),
          onConfirm: () => { this.viewModel.continueSavedGame(); this.playTimeStateChanged(); },
          onCancel: () => { this.viewModel.newGameAsync(); }
        }).id('sudoku-save-prompt')
      }

      if (this.viewModel.status === GameStatus.OVER && !this.viewModel.resumePending) {
        GameResultDialog({ shareGameId: 'sudoku',
          symbol: $r('sys.symbol.checkmark_circle'),
          celebrate: true,
          symbolColor: SemanticColors.success,
          title: $r('app.string.result_sudoku_complete'),
          primaryText: $r('app.string.result_new_game'),
          onPrimary: () => {
            if (this.viewModel.dailyChallengeDate.length > 0) { this.viewModel.restartGame(); }
            else { this.viewModel.newGameAsync(); }
          }, showSecondary: true,
          secondaryText: $r('app.string.action_back'), onSecondary: () => { this.pathStack.pop(); }
        })
      }

      if (this.viewModel.confirmExit) {
        ExitConfirmDialog({
          description: LocalGameSave.exitDescription('sudoku', this.viewModel.dailyChallengeDate.length > 0, this.viewModel.willSaveOnExit()),
          onConfirm: () => {
            this.pathStack.pop();
          },
          onCancel: () => { this.viewModel.dismissExitConfirm(); }
        })
      }
    }.width('100%').height('100%')
      .focusable(true).defaultFocus(true)
      .onKeyEvent((event: KeyEvent): boolean => { return this.handleKeyEvent(event); })
  }

  build() {
    PageDestination({ gameId: 'sudoku', header: () => { this.PageHeader(); }, content: () => { this.PageContent(); } })
  }
}
