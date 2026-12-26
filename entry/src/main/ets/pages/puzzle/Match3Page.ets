import { PageDestination } from '../../components/PageDestination';
import { resolveString } from '../../common/I18nUtils';
import { GameSessionTransfer } from '../../common/GameSessionTransfer';
/**
 * 消消乐（Match3）—— View 层（展示与交互）
 *
 * 只持有 @Local viewModel，读取其 @Trace 状态、转发操作；不 import Model 类型。
 * 规则见 model/game/Match3Model.ets，状态编排见 viewmodel/Match3ViewModel.ets。
 */
import { SemanticColors, RadiusTokens, FontTokens, ShadowTokens, SpacingTokens } from '../../common/DesignTokens';
import { GameHeader } from '../../components/GameHeader';
import { GameStatus } from '../../common/GameConstants';
import { SafeAreaInsets, SafeAreaState } from '../../common/SafeAreaInsets';
import { GameResultDialog } from '../../components/GameResultDialog';
import { ExitConfirmDialog } from '../../components/ExitConfirmDialog';
import { widgetLaunch } from '../../widgets/WidgetLaunch';
import { DailyChallengeSpec, dailyChallengeSession } from '../../common/DailyChallenge';
import { LocalGameSave } from '../../common/LocalGameSave';
import { ScreenUtils } from '../../common/ScreenUtils';
import { range } from '../../common/Range';
import { GameLifecycleBus } from '../../common/GameLifecycleBus';
import { Match3ViewModel } from '../../viewmodel/Match3ViewModel';

const ROWS = 8;
const COLS = 8;
const GAP = 3;

@ComponentV2
export struct Match3Page {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Local safeArea: SafeAreaState = SafeAreaInsets.state;
  @Local viewModel: Match3ViewModel = new Match3ViewModel();
  @Local cell: number = 36;
  @Local boardSize: number = 320;
  private rowIdx: number[] = range(ROWS);
  private colIdx: number[] = range(COLS);
  @Local a11yGemFormat: string = '';

  @Monitor('viewModel.status', 'viewModel.confirmExit', 'viewModel.resumePending')
  playTimeStateChanged(): void { GameLifecycleBus.updatePlayTime(this.viewModel); }

  aboutToAppear(): void {
    this.initBoardSize();
    const context = this.getUIContext().getHostContext();
    if (context) {
      this.a11yGemFormat = resolveString($r('app.string.a11y_match3_gem_format'), context);
    }
    GameLifecycleBus.attach(this.viewModel);
    const daily: DailyChallengeSpec | null = dailyChallengeSession.take('match3');
    if (daily !== null) {
      this.viewModel.startDailyChallenge(daily);
    } else {
      const continued: boolean = GameSessionTransfer.restore(this.viewModel);
      if (continued || this.viewModel.offerSavedGame()) {
        if (widgetLaunch.takeResume('match3')) { this.viewModel.continueSavedGame(); }
      } else {
        widgetLaunch.takeResume('match3');
        this.viewModel.startGame();
      }
    }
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

  initBoardSize(widthVp: number = ScreenUtils.windowWidthVp(), heightVp: number = 0): void {
    const frame: number = (COLS - 1) * GAP + 8;
    const edge: number = frame + SpacingTokens.xl * 2;
    this.cell = heightVp > 0
      ? ScreenUtils.calcCellForArea(widthVp, heightVp, COLS, ROWS, 360, edge, (ROWS - 1) * GAP + 8)
      : ScreenUtils.calcCellForWidth(widthVp, COLS, 360, edge);
    this.boardSize = this.cell * COLS + (COLS - 1) * GAP + 8;
  }

  private step(): number { return this.cell + GAP; }

  /** 六种原创宝石图案，对应游戏规则中的类型编号。 */
  getGemImage(type: number): Resource {
    switch (type) {
      case 0: return $r('app.media.play_gem_0');
      case 1: return $r('app.media.play_gem_1');
      case 2: return $r('app.media.play_gem_2');
      case 3: return $r('app.media.play_gem_3');
      case 4: return $r('app.media.play_gem_4');
      case 5: return $r('app.media.play_gem_5');
      default: return $r('app.media.play_gem_0');
    }
  }

  @Styles
  pressedFeedback() {
    .opacity(0.72)
    .scale({ x: 0.96, y: 0.96 })
  }

  @Builder
  PageHeader() {
    GameHeader({ gameId: 'match3', pathStack: this.pathStack, hasProgress: (): boolean => this.viewModel.hasProgress(),
          gameTitle: $r('app.string.game_match3_name'),
          showScore: false,
          showPause: false,
          showDifficulty: false,
          dailyChallengeLocked: this.viewModel.dailyChallengeDate.length > 0,
          onBack: () => { this.requestExit(); },
          onPauseToggle: () => {},
          onRestart: () => { this.viewModel.startGame(); }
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
            : $r('app.string.daily_challenge_pill_score', this.viewModel.dailyChallengeDate, this.viewModel.dailyTargetScore))
            .fontSize(FontTokens.sizeCaption).fontWeight(FontWeight.Medium)
            .fontColor(this.viewModel.dailyChallengeCompleted ? SemanticColors.successText : SemanticColors.primary)
            .padding({ left: SpacingTokens.md, right: SpacingTokens.md, top: SpacingTokens.xs, bottom: SpacingTokens.xs })
            .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.full)
            .margin({ top: SpacingTokens.xs }).id('match3-daily-pill')
        }

        // 指标区：得分 / 最高分 / 剩余步数
        Row() {
          Column() {
            Text($r('app.string.score_label')).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary)
            Text('' + this.viewModel.score).id('match3-score').fontSize(FontTokens.sizeHeadline).fontWeight(FontTokens.weightBold).fontColor(SemanticColors.accent)
          }.layoutWeight(1).padding(8).backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.base)
          .alignItems(HorizontalAlign.Center).margin({ left: 16 })

          Column() {
            Text($r('app.string.high_score_label')).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary)
            Text('' + this.viewModel.highScore).fontSize(FontTokens.sizeHeadline).fontWeight(FontTokens.weightBold).fontColor(SemanticColors.textPrimary)
          }.layoutWeight(1).padding(8).backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.base)
          .alignItems(HorizontalAlign.Center).margin({ left: 4, right: 4 })

          Column() {
            Text($r('app.string.game_match3_moves_label')).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary)
            Text('' + this.viewModel.movesLeft).id('match3-moves').fontSize(FontTokens.sizeHeadline).fontWeight(FontTokens.weightBold).fontColor(SemanticColors.warningText)
          }.layoutWeight(1).padding(8).backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.base)
          .alignItems(HorizontalAlign.Center).margin({ right: 16 })
        }.margin({ top: 12, bottom: 12 })

        // 棋盘
        Column() {
          Column() {
            ForEach(this.rowIdx, (r: number) => {
            Row() {
              ForEach(this.colIdx, (c: number) => {
                Stack() {
                  // 中性底板让不同颜色的宝石图案保持清晰。
                  Column()
                    .width(this.cell).height(this.cell)
                    .borderRadius(RadiusTokens.md)
                    .backgroundColor($r('app.color.play_cell_background'))
                    .backgroundImage($r('app.media.play_match3_well'))
                    .backgroundImageSize({ width: '100%', height: '100%' })

                  Image(this.getGemImage(this.viewModel.gemType(r, c)))
                    .id('match3-gem-' + r + '-' + c + '-' + this.viewModel.gemType(r, c))
                    .width(this.cell * 0.88).height(this.cell * 0.88)
                    .objectFit(ImageFit.Contain)
                    .opacity(this.viewModel.specialAt(r, c) === 4 ? 0.55 : 1)

                  // 特殊宝石标记：横向(1)/纵向(2)/炸弹(3)/彩虹(4)
                  if (this.viewModel.specialAt(r, c) === 1) {
                    Row()
                      .width(this.cell * 0.82).height(4)
                      .borderRadius(2).backgroundColor(SemanticColors.textOnPrimary)
                      .hitTestBehavior(HitTestMode.None)
                    Text('↔').fontSize(Math.max(10, this.cell * 0.34)).fontWeight(FontWeight.Bold)
                      .fontColor(SemanticColors.textOnPrimary)
                      .backgroundColor(SemanticColors.primary).borderRadius(RadiusTokens.xs)
                      .padding({ left: 2, right: 2 }).hitTestBehavior(HitTestMode.None)
                  } else if (this.viewModel.specialAt(r, c) === 2) {
                    Column()
                      .width(4).height(this.cell * 0.82)
                      .borderRadius(2).backgroundColor(SemanticColors.textOnPrimary)
                      .hitTestBehavior(HitTestMode.None)
                    Text('↕').fontSize(Math.max(10, this.cell * 0.34)).fontWeight(FontWeight.Bold)
                      .fontColor(SemanticColors.textOnPrimary)
                      .backgroundColor(SemanticColors.primary).borderRadius(RadiusTokens.xs)
                      .padding({ left: 2, right: 2 }).hitTestBehavior(HitTestMode.None)
                  } else if (this.viewModel.specialAt(r, c) === 3) {
                    Column()
                      .width(this.cell * 0.92).height(this.cell * 0.92)
                      .borderRadius(RadiusTokens.md)
                      .border({ width: 2.5, color: SemanticColors.warning, radius: RadiusTokens.md })
                      .hitTestBehavior(HitTestMode.None)
                    SymbolGlyph($r('sys.symbol.bolt_fill'))
                      .fontSize(Math.max(12, this.cell * 0.42))
                      .fontColor([SemanticColors.warning])
                      .hitTestBehavior(HitTestMode.None)
                  } else if (this.viewModel.specialAt(r, c) === 4) {
                    Column()
                      .width(this.cell * 0.92).height(this.cell * 0.92)
                      .borderRadius(RadiusTokens.full)
                      .border({ width: 2.5, color: SemanticColors.accent, radius: RadiusTokens.full })
                      .backgroundColor(SemanticColors.selectionSurface)
                      .hitTestBehavior(HitTestMode.None)
                    SymbolGlyph($r('sys.symbol.star_fill'))
                      .fontSize(Math.max(14, this.cell * 0.5))
                      .fontColor([SemanticColors.primary])
                      .hitTestBehavior(HitTestMode.None)
                  }

                  // 提示高亮
                  if (this.viewModel.isHinted(r, c)) {
                    Column()
                      .width(this.cell).height(this.cell)
                      .borderRadius(RadiusTokens.md)
                      .border({ width: 2.5, color: SemanticColors.accent, radius: RadiusTokens.md })
                      .hitTestBehavior(HitTestMode.None)
                  }

                  // 选中高亮：边框 + 缩放
                  if (this.viewModel.isSelected(r, c)) {
                    Column()
                      .width(this.cell).height(this.cell)
                      .borderRadius(RadiusTokens.md)
                      .border({ width: 3, color: SemanticColors.primary, radius: RadiusTokens.md })
                      .scale({ x: 1.1, y: 1.1 })
                      .animation({ duration: 150, curve: Curve.EaseOut, playMode: PlayMode.Normal })
                  }
                }
                .width(this.cell).height(this.cell)
                .id('match3-cell-' + r + '-' + c)
                .gesture(PanGesture({ fingers: 1, direction: PanDirection.All, distance: SpacingTokens.md })
                  .onActionEnd((event: GestureEvent) => {
                    if (Math.abs(event.offsetX) > Math.abs(event.offsetY)) {
                      this.viewModel.slideFrom(r, c, event.offsetX > 0 ? 1 : -1, 0);
                    } else { this.viewModel.slideFrom(r, c, 0, event.offsetY > 0 ? 1 : -1); }
                  }))
                .margin({ left: c > 0 ? GAP : 0, top: r > 0 ? GAP : 0 })
                .accessibilityText(
                  this.a11yGemFormat
                    .replace('%1$d', '' + (r + 1))
                    .replace('%2$d', '' + (c + 1))
                    .replace('%3$d', '' + (this.viewModel.gemType(r, c) + 1))
                )
                .stateStyles({ pressed: this.pressedFeedback }).onClick(() => { this.viewModel.onGemClick(r, c); })
              }, (c: number) => c.toString())
            }
            }, (r: number) => r.toString())
          }
          .width(this.boardSize)
          .padding(4)
          .backgroundColor($r('app.color.play_board_background'))
          .backgroundImage($r('app.media.play_match3_board'))
          .backgroundImageSize({ width: '100%', height: '100%' })
          .borderRadius(RadiusTokens.base)
        }
        .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
        .onAreaChange((oldValue: Area, newValue: Area) => {
          const width: number = parseFloat(newValue.width as string);
          const height: number = parseFloat(newValue.height as string);
          if (Number.isFinite(width) && Number.isFinite(height) && width > 0 && height > 0) {
            this.initBoardSize(width, height);
          }
        })

        Row({ space: SpacingTokens.sm }) {
          if (this.viewModel.comboLevel >= 2) {
            Text($r('app.string.match3_combo', this.viewModel.comboLevel))
              .fontSize(FontTokens.sizeBody).fontWeight(FontWeight.Bold)
              .fontColor(SemanticColors.warningText)
              .padding({ left: SpacingTokens.sm, right: SpacingTokens.sm, top: SpacingTokens.xs, bottom: SpacingTokens.xs })
              .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.full)
              .id('match3-combo')
          }
          Text($r('app.string.match3_swap_hint')).fontSize(FontTokens.sizeBodySmall).fontColor(SemanticColors.textSecondary)
            .layoutWeight(1).textAlign(TextAlign.Center)
          if (this.viewModel.status === GameStatus.PLAYING) {
            Button($r('app.string.match3_hint_action'), { type: ButtonType.Normal })
              .height(34).padding({ left: SpacingTokens.md, right: SpacingTokens.md })
              .fontSize(FontTokens.sizeBodySmall).fontWeight(FontWeight.Medium)
              .fontColor(SemanticColors.primary).backgroundColor(SemanticColors.surface)
              .borderRadius(RadiusTokens.full).border({ width: 1, color: SemanticColors.primary })
              .id('match3-hint')
              .onClick(() => { this.viewModel.showHint(); })
          }
        }.width('100%').padding({ left: SpacingTokens.base, right: SpacingTokens.base, top: SpacingTokens.xs, bottom: SpacingTokens.base })
      }.width('100%').height('100%').padding({ bottom: this.safeArea.bottom })

      // 步数用尽结算弹窗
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
        GameResultDialog({ shareGameId: 'match3',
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

      // 对局中返回确认弹窗
      if (this.viewModel.confirmExit) {
        ExitConfirmDialog({
          description: LocalGameSave.exitDescription('match3', this.viewModel.dailyChallengeDate.length > 0, this.viewModel.willSaveOnExit()),
          onConfirm: () => { this.pathStack.pop(); },
          onCancel: () => { this.viewModel.dismissExitConfirm(); }
        })
      }
    }.width('100%').height('100%')
  }

  build() {
    PageDestination({ gameId: 'match3', header: () => { this.PageHeader(); }, content: () => { this.PageContent(); } })
  }
}
