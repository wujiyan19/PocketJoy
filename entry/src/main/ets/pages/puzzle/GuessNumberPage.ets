import { PageDestination } from '../../components/PageDestination';
import { resolveString } from '../../common/I18nUtils';
import { GameSessionTransfer } from '../../common/GameSessionTransfer';
import { LocalGameSave } from '../../common/LocalGameSave';
/**
 * 猜数字 —— View 层（纯展示与组装）
 *
 * 只持有 @Local viewModel，读取其 @Trace 状态、转发操作；不 import Model 类型。
 * 规则见 model/game/GuessNumberModel.ets，状态编排见 viewmodel/GuessNumberViewModel.ets。
 */
import { SemanticColors, RadiusTokens, FontTokens, ShadowTokens, SpacingTokens } from '../../common/DesignTokens';
import { GameHeader } from '../../components/GameHeader';
import { GameDifficulty, GameStatus } from '../../common/GameConstants';
import { SafeAreaInsets, SafeAreaState } from '../../common/SafeAreaInsets';
import { GameResultDialog } from '../../components/GameResultDialog';
import { ExitConfirmDialog } from '../../components/ExitConfirmDialog';
import { widgetLaunch } from '../../widgets/WidgetLaunch';
import { GameLifecycleBus } from '../../common/GameLifecycleBus';
import { range } from '../../common/Range';

import { GuessNumberViewModel, GuessRecord } from '../../viewmodel/GuessNumberViewModel';

@ComponentV2
export struct GuessNumberPage {
  @Param pathStack: NavPathStack = new NavPathStack();
  @Local safeArea: SafeAreaState = SafeAreaInsets.state;
  @Local viewModel: GuessNumberViewModel = new GuessNumberViewModel();

  @Monitor('viewModel.status', 'viewModel.confirmExit', 'viewModel.resumePending')
  playTimeStateChanged(): void { GameLifecycleBus.updatePlayTime(this.viewModel); }

  aboutToAppear(): void {
    GameLifecycleBus.attach(this.viewModel);
    const continued: boolean = GameSessionTransfer.restore(this.viewModel);
    if (continued || this.viewModel.offerSavedGame()) {
      if (widgetLaunch.takeResume('guessnumber')) { this.viewModel.continueSavedGame(); }
    } else {
      widgetLaunch.takeResume('guessnumber');
      this.viewModel.startGame();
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

  getResultColor(a: number): ResourceColor {
    if (a === this.viewModel.getSecretLength()) { return SemanticColors.successText; }
    return SemanticColors.warningText;
  }

  getInputColor(): ResourceColor {
    if (this.viewModel.isInputComplete()) { return SemanticColors.successText; }
    return SemanticColors.textPrimary;
  }

  getKeyFontSize(key: string): number {
    if (key === 'submit') { return FontTokens.sizeBody; }
    return 24;
  }

  getKeyFontColor(key: string): ResourceColor {
    if (key === 'submit') {
      if (this.viewModel.isInputComplete()) { return SemanticColors.textOnPrimary; }
      return SemanticColors.textTertiary;
    }
    if (key === '⌫') { return SemanticColors.errorText; }
    return $r('app.color.play_piece_text');
  }

  getKeyBgColor(key: string): ResourceColor {
    if (key === 'submit') {
      if (this.viewModel.isInputComplete()) { return SemanticColors.primary; }
      return $r('app.color.play_cell_alternate');
    }
    if (key === '⌫') { return SemanticColors.selectionSurface; }
    return $r('app.color.play_cell_background');
  }

  getKeyShadow(key: string): ShadowOptions | undefined {
    if (key === 'submit' && this.viewModel.isInputComplete()) {
      return ShadowTokens.button;
    }
    return undefined;
  }

  getKeyA11yText(key: string): string {
    if (key === '⌫') {
      const context = this.getUIContext().getHostContext();
      if (context) {
        return resolveString($r('app.string.a11y_keypad_delete'), context);
      }
      return 'Delete';
    }
    if (key === 'submit') {
      const context = this.getUIContext().getHostContext();
      if (context) {
        return resolveString($r('app.string.a11y_keypad_submit'), context);
      }
      return 'Submit';
    }
    return key;
  }

  @Styles
  pressedFeedback() {
    .opacity(0.72)
    .scale({ x: 0.96, y: 0.96 })
  }

  @Builder
  PageHeader() {
    GameHeader({ gameId: 'guessnumber', pathStack: this.pathStack, hasProgress: (): boolean => this.viewModel.hasProgress(), gameTitle: $r('app.string.game_guessnumber_name'),
          // subtitle 仅在 showScore 为 false 时显示，不关掉的话「尝试 N / M」永远被吃掉
          showScore: false,
          subtitle: $r('app.string.game_guessnumber_subtitle_format', this.viewModel.tries, this.viewModel.getMaxTries()),
          difficulty: this.viewModel.difficulty,
          onDifficultyChange: (d: GameDifficulty) => { this.viewModel.changeDifficulty(d); },
          onBack: () => { this.requestExit(); },
          showPause: false,
          onPauseToggle: () => {},
          onRestart: () => { this.viewModel.startGame(); } })
  }

  @Builder
  PageContent() {
    Stack() {
      Column().width('100%').height('100%')
        .linearGradient({ angle: 180, colors: [[SemanticColors.gradientScreen[0], 0], [SemanticColors.gradientScreen[1], 0.5], [SemanticColors.gradientScreen[2], 1]] })

      Column() {


        Scroll() {
        Column() {
        Column() {
          Text($r('app.string.guess_hint_length_format', this.viewModel.getSecretLength()))
            .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodySmall)
            .fontColor(SemanticColors.textTertiary).margin({ top: SpacingTokens.sm })
        }.alignItems(HorizontalAlign.Center).margin({ bottom: SpacingTokens.md })

        Column() {
          Row({ space: SpacingTokens.xs }) {
            SymbolGlyph($r('sys.symbol.list_bullet'))
              .fontSize(12).fontColor([SemanticColors.accent])
            Text($r('app.string.guess_records_title'))
              .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodySmall)
              .fontColor(SemanticColors.textTertiary).margin({ bottom: 0 })
          }.width('100%').margin({ bottom: SpacingTokens.xs })
          Text($r('app.string.guess_ab_legend')).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textSecondary)
            .width('100%').margin({ bottom: SpacingTokens.sm })

          List() {
            ForEach(this.viewModel.records, (rec: GuessRecord, index: number) => {
              ListItem() {
                Row() {
                  Text('#' + (this.viewModel.records.length - index))
                    .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodySmall)
                    .fontColor(SemanticColors.textTertiary).width(28)
                  Text(rec.guess).fontWeight(FontWeight.Bold)
                    .fontColor(SemanticColors.textPrimary).margin({ left: SpacingTokens.sm }).fontSize(FontTokens.sizeSubtitle)
                  Text(rec.a + 'A' + rec.b + 'B').fontWeight(FontWeight.Bold)
                    .fontColor(this.getResultColor(rec.a))
                    .margin({ left: SpacingTokens.md }).fontSize(FontTokens.sizeBodyLarge)
                  Blank()
                }.width('100%').padding({ left: SpacingTokens.sm, right: SpacingTokens.sm })
              }.height(40)
            }, (rec: GuessRecord) => rec.seq.toString())
          }.layoutWeight(1).constraintSize({ maxHeight: Math.min(this.viewModel.records.length * 40, 240) })
          .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.base)
          .width('100%')
        }.layoutWeight(1)

        Column() {
          Row({ space: SpacingTokens.sm }) {
            ForEach(range(this.viewModel.getSecretLength()), (slot: number) => {
              Text(this.viewModel.input.charAt(slot)).id('guess-slot-' + slot).fontFamily(FontTokens.family)
                .fontSize(FontTokens.sizeHeadline).fontWeight(FontWeight.Bold).fontColor(this.getInputColor()).textAlign(TextAlign.Center)
                .layoutWeight(1).height($r('app.float.home_action_min_height')).borderRadius(RadiusTokens.sm)
                .backgroundColor(SemanticColors.surface).border({ width: slot === this.viewModel.input.length ? 2 : 1,
                  color: slot === this.viewModel.input.length ? SemanticColors.primary : $r('app.color.play_piece_border') })
            }, (slot: number) => slot.toString())
          }.width('100%').margin({ bottom: SpacingTokens.md })

          this.KeyRow(['1', '2', '3'])
          this.KeyRow(['4', '5', '6'])
          this.KeyRow(['7', '8', '9'])
          this.KeyRow(['⌫', '0', 'submit'])
        }.padding({ bottom: SpacingTokens.lg })
          .backgroundImage($r('app.media.play_guess_panel'))
          .backgroundImageSize({ width: '100%', height: '100%' })
        }.width('100%').height('100%').constraintSize({ minHeight: $r('app.float.guess_content_min_height') })
          .padding({ left: SpacingTokens.base, right: SpacingTokens.base })
        }.width('100%').layoutWeight(1).id('guess-content-scroll')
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

            if (this.viewModel.isWin && !this.viewModel.resumePending) {
        GameResultDialog({ shareGameId: 'guessnumber',
          symbol: $r('sys.symbol.checkmark_circle'),
          celebrate: true,
          symbolColor: SemanticColors.success,
          title: $r('app.string.result_guess_win'),
          detail: $r('app.string.result_detail_guess_win_format', this.viewModel.secret, this.viewModel.tries),
          detailColor: SemanticColors.warning,
          showDetail: true,
          primaryText: $r('app.string.result_play_again'),
          onPrimary: () => { this.viewModel.startGame(); },
          showSecondary: true, secondaryText: $r('app.string.action_back'), onSecondary: () => { this.pathStack.pop(); },
          cardStyle: true
        })
      } else if (this.viewModel.status === GameStatus.OVER && !this.viewModel.resumePending) {
        GameResultDialog({ shareGameId: 'guessnumber',
          symbol: $r('sys.symbol.xmark_circle'),
          symbolColor: SemanticColors.error,
          title: $r('app.string.result_guess_fail_format', this.viewModel.getMaxTries()),
          detail: $r('app.string.result_detail_guess_fail_format', this.viewModel.secret),
          detailColor: SemanticColors.error,
          showDetail: true,
          primaryText: $r('app.string.result_play_again'),
          onPrimary: () => { this.viewModel.startGame(); },
          showSecondary: true, secondaryText: $r('app.string.action_back'), onSecondary: () => { this.pathStack.pop(); },
          cardStyle: true
        })
      }

      if (this.viewModel.confirmExit) {
        ExitConfirmDialog({
          description: LocalGameSave.exitDescription('guessnumber', false, this.viewModel.willSaveOnExit()),
          onConfirm: () => { this.pathStack.pop(); },
          onCancel: () => { this.viewModel.dismissExitConfirm(); }
        })
      }
    }.width('100%').height('100%')
  }

  build() {
    PageDestination({ gameId: 'guessnumber', header: () => { this.PageHeader(); }, content: () => { this.PageContent(); } })
  }

  @Builder
  KeyRow(keys: string[]) {
    Row({ space: SpacingTokens.sm }) {
      ForEach(keys, (key: string) => {
        Button() {
          Stack() {
            Image($r('app.media.play_guess_key'))
              .width('100%').height('100%').objectFit(ImageFit.Fill)
            if (key === '⌫') {
              SymbolGlyph($r('sys.symbol.delete_left'))
                .fontSize(20).fontColor([this.getKeyFontColor(key)])
            } else if (key === 'submit') {
              Text($r('app.string.guess_confirm'))
                .fontFamily(FontTokens.family)
                .fontSize(this.getKeyFontSize(key))
                .fontColor(this.getKeyFontColor(key))
            } else {
              Text(key)
                .fontFamily(FontTokens.family)
                .fontSize(this.getKeyFontSize(key))
                .fontColor(this.getKeyFontColor(key))
            }
          }
          .width('100%').height('100%')
        }
        .layoutWeight(1).height(52)
        .id('guess-key-' + (key === '⌫' ? 'delete' : key))
        .enabled(key === 'submit' ? this.viewModel.isInputComplete() : key === '⌫' ? this.viewModel.input.length > 0 :
          !this.viewModel.isInputComplete() && !this.viewModel.input.includes(key))
        .backgroundColor(this.getKeyBgColor(key))
        .borderRadius(RadiusTokens.base)
        .shadow(this.getKeyShadow(key))
        .accessibilityText(this.getKeyA11yText(key))
        .stateStyles({ pressed: this.pressedFeedback }).onClick(() => {
          if (key === '⌫') { this.viewModel.deleteDigit(); }
          else if (key === 'submit') { this.viewModel.submit(); }
          else { this.viewModel.pushDigit(key); }
        })
      }, (key: string) => key)
    }
    .width('100%')
    .margin({ bottom: SpacingTokens.sm })
  }
}
