/**
 * 精选 Tab — 横幅 + 最近游玩入口 + 新游与热门推荐栅格
 * 原先是 Index.ets 内的 @Builder，抽出后横幅与卡片栅格自持，
 * 通过参数接收各组游戏、onGameClick 透出点击，不感知路由与数据层。
 */
import { SemanticColors, FontTokens, RadiusTokens, SpacingTokens } from '../../common/DesignTokens';
import { GameInfo } from '../../common/GameConstants';
import { GameCard } from '../../components/GameCard';
import { HomeHeader } from '../../components/HomeHeader';
import { HarmonyMotion } from '../../common/HarmonyMotion';
import { resolveString } from '../../common/I18nUtils';


@ComponentV2
export struct FeaturedTab {
  /** 已按热度排好的展示列表 */
  @Param games: GameInfo[] = [];
  @Param newGames: GameInfo[] = [];
  /** 按最近游玩顺序排列，与主页和「我的」共用持久化记录。 */
  @Param recentGames: GameInfo[] = [];
  @Param savedGames: GameInfo[] = [];
  @Param favoriteGames: GameInfo[] = [];
  @Param favoriteIds: string[] = [];
  @Param onToggleFavorite: (gameId: string) => void = () => {};
  @Param onResumeGameClick: (game: GameInfo) => void = () => {};
  @Param onGameClick: (game: GameInfo) => void = () => {};
  @Param onHistoryClick: () => void = () => {};
  @Param onSettingsClick: () => void = () => {};
  @Param encouragement: Resource = $r('app.string.home_banner_subtitle');
  @Param onRefreshClick: () => void = () => {};
  @Param dailyChallengeGame: GameInfo | undefined = undefined;
  @Param dailyChallengeDate: string = '';
  @Param dailyChallengeCompleted: boolean = false;
  @Param dailyChallengeStreak: number = 0;
  @Param dailyChallengeTargetScore: number = 0;
  @Param onDailyChallengeClick: () => void = () => {};

  build() {
    Column() {
      HomeHeader({ title: $r('app.string.tab_featured'), onSettingsClick: this.onSettingsClick })
      Scroll() {
        Column() {
          if (this.savedGames.length > 0) { this.ContinueGames() }
          if (this.favoriteGames.length > 0) { this.FavoriteGames() }
          this.Banner()
          if (this.dailyChallengeGame !== undefined) { this.DailyChallengeCard() }

          this.RecentGames()

          Row() {
            Text($r('app.string.home_daily_recommendation'))
              .fontFamily(FontTokens.family)
              .fontSize($r('app.float.home_section_title_size'))
              .fontWeight(FontTokens.weightSemibold)
              .fontColor(SemanticColors.textPrimary)
            Text($r('app.string.home_daily_subtitle'))
              .fontFamily(FontTokens.family)
              .fontSize(FontTokens.sizeBodySmall)
              .fontColor(SemanticColors.textTertiary)
              .margin({ left: SpacingTokens.sm })
              .layoutWeight(1)
            Button($r('app.string.home_daily_refresh'))
              .id('featured-refresh-button')
              .type(ButtonType.Normal)
              .constraintSize({ minHeight: $r('app.float.home_action_min_height') })
              .padding({ left: SpacingTokens.sm, right: SpacingTokens.sm })
              .fontSize(FontTokens.sizeBody).fontColor(SemanticColors.primary)
              .backgroundColor(Color.Transparent).borderRadius(RadiusTokens.base)
              .clickEffect(HarmonyMotion.press(this.getUIContext()))
              .accessibilityText($r('app.string.home_daily_refresh_a11y'))
              .onClick(() => { this.onRefreshClick(); })
          }
          .width('100%')
          .padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal, top: $r('app.float.home_section_gap'), bottom: SpacingTokens.md })

          GridRow({
            gutter: { x: $r('app.float.home_grid_gap_horizontal'), y: $r('app.float.home_grid_gap_vertical') },
            columns: { xs: 2, sm: 4, md: 8, lg: 12 },
            breakpoints: { value: ['320vp', '600vp', '840vp'], reference: BreakpointsReference.WindowSize }
          }) {
            ForEach(this.games, (game: GameInfo) => {
              GridCol({ span: { xs: 2, sm: 2, md: 2, lg: 3 } }) {
                GameCard({
                  game: game,
                  isFavorite: this.favoriteIds.includes(game.id),
                  onToggleFavorite: () => { this.onToggleFavorite(game.id); },
                  onTap: () => { this.onGameClick(game); }
                }).id('daily-game-' + game.id)
              }
            }, (game: GameInfo) => game.id + '_' + game.playTimeMs.toString() + '_' + (this.favoriteIds.includes(game.id) ? '1' : '0'))
          }
          .width('100%')
          .padding({
            left: SpacingTokens.pageHorizontal,
            right: SpacingTokens.pageHorizontal
          })
          this.NewGames()
        }
        .width('100%')
      }
      .width('100%').layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)
    }
    .width('100%').height('100%')
    .backgroundColor(SemanticColors.bg)
  }

  @Builder
  NewGames() {
    Column() {
      Text($r('app.string.collection_new'))
        .fontFamily(FontTokens.family).fontSize($r('app.float.home_section_title_size'))
        .fontWeight(FontTokens.weightSemibold).fontColor(SemanticColors.textPrimary).width('100%')
        .margin({ bottom: SpacingTokens.md })
      GridRow({ gutter: { x: $r('app.float.home_grid_gap_horizontal'), y: $r('app.float.home_grid_gap_vertical') },
        columns: { xs: 2, sm: 4, md: 8, lg: 12 },
        breakpoints: { value: ['320vp', '600vp', '840vp'], reference: BreakpointsReference.WindowSize } }) {
        ForEach(this.newGames, (game: GameInfo) => {
          GridCol({ span: { xs: 2, sm: 2, md: 2, lg: 3 } }) {
            GameCard({
              game: game,
              isFavorite: this.favoriteIds.includes(game.id),
              onToggleFavorite: () => { this.onToggleFavorite(game.id); },
              onTap: () => { this.onGameClick(game); }
            })
          }
        }, (game: GameInfo) => game.id + '_' + game.playTimeMs.toString() + '_' + (this.favoriteIds.includes(game.id) ? '1' : '0'))
      }.width('100%')
    }.width('100%').padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal,
      top: $r('app.float.home_section_gap'), bottom: $r('app.float.home_tab_content_inset') })
  }

  @Builder
  RecentGames() {
    Column() {
      Row({ space: SpacingTokens.sm }) {
        SymbolGlyph($r('sys.symbol.clock'))
          .fontSize(FontTokens.sizeBodyLarge)
          .fontColor([SemanticColors.primary])
        Text($r('app.string.home_recent_title'))
          .fontFamily(FontTokens.family)
          .fontSize($r('app.float.home_section_title_size'))
          .fontWeight(FontTokens.weightSemibold)
          .fontColor(SemanticColors.textPrimary)
          .layoutWeight(1)
        Button() {
          Row({ space: SpacingTokens.xs }) {
            Text($r('app.string.home_recent_view_all'))
              .fontFamily(FontTokens.family)
              .fontSize(FontTokens.sizeBody)
              .fontColor(SemanticColors.primary)
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(FontTokens.sizeBodySmall)
              .fontColor([SemanticColors.primary])
          }
        }
        .id('featured_history_button')
        .type(ButtonType.Normal)
        .constraintSize({ minHeight: $r('app.float.play_history_action_min_height') })
        .padding({ left: SpacingTokens.sm, right: SpacingTokens.sm })
        .borderRadius(RadiusTokens.base)
        .backgroundColor(Color.Transparent)
        .clickEffect(HarmonyMotion.press(this.getUIContext()))
        .accessibilityText($r('app.string.play_history_title'))
        .onClick(() => { this.onHistoryClick(); })
      }
      .width('100%')
      .padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal,
        top: $r('app.float.home_section_gap'), bottom: SpacingTokens.sm })

      // 最近首项变化时重建横向滚动容器，让刚玩的游戏回到可见位置。
      // 普通切换 Tab 时保留滚动位置。
      if (this.recentGames.length > 0) {
        ForEach([this.recentGames[0].id], (latestId: string) => {
          Scroll() {
            Row({ space: SpacingTokens.md }) {
              ForEach(this.recentGames, (game: GameInfo) => {
                this.RecentGame(game)
              }, (game: GameInfo) => game.id + '_' + game.playTimeMs.toString())
            }
            .padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal })
          }
          .id('featured_recent_scroll')
          .width('100%')
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }, (latestId: string) => latestId)
      } else {
        Text($r('app.string.play_history_empty_desc'))
          .fontFamily(FontTokens.family)
          .fontSize(FontTokens.sizeBody)
          .fontColor(SemanticColors.textTertiary)
          .width('100%')
          .padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal,
            bottom: SpacingTokens.sm })
      }
    }
    .width('100%')
  }

  @Builder
  RecentGame(game: GameInfo) {
    Button() {
      Column({ space: SpacingTokens.sm }) {
        Column() {
          Image(game.icon)
            .width($r('app.float.home_compact_icon_size'))
            .height($r('app.float.home_compact_icon_size'))
            .objectFit(ImageFit.Contain)
        }
        .width($r('app.float.home_continue_icon_size'))
        .height($r('app.float.home_continue_icon_size'))
        .borderRadius(RadiusTokens.base)
        .backgroundColor(SemanticColors.gameIconBackground)
        .justifyContent(FlexAlign.Center)

        Text(game.name)
          .fontFamily(FontTokens.family)
          .fontSize(FontTokens.sizeBody)
          .fontWeight(FontTokens.weightMedium)
          .fontColor(SemanticColors.textPrimary)
          .width('100%')
          .textAlign(TextAlign.Center)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text($r('app.string.home_replay'))
          .fontFamily(FontTokens.family)
          .fontSize(FontTokens.sizeCaption)
          .fontColor(SemanticColors.textTertiary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
    }
    .id('recent_game_' + game.id)
    .type(ButtonType.Normal)
    .width($r('app.float.home_recent_card_width'))
    .constraintSize({ minHeight: $r('app.float.home_compact_recent_height') })
    .padding(SpacingTokens.sm)
    .borderRadius(RadiusTokens.lg)
    .backgroundColor(SemanticColors.surface)
    .renderGroup(true)
    .clickEffect(HarmonyMotion.press(this.getUIContext(), true))
    .accessibilityGroup(true)
    .accessibilityText(resolveString(game.name, this.getUIContext().getHostContext()))
    .accessibilityDescription($r('app.string.home_replay'))
    .onClick(() => { this.onGameClick(game); })
  }

  @Builder
  ContinueCard(game: GameInfo, compact: boolean) {
    Button() {
      Row({ space: SpacingTokens.sm }) {
        Image(game.icon).width($r('app.float.home_continue_icon_size')).height($r('app.float.home_continue_icon_size'))
          .objectFit(ImageFit.Contain).accessibilityLevel('no')
        Column({ space: SpacingTokens.xs }) {
          Text(game.name).fontSize(FontTokens.sizeBodyLarge).fontWeight(FontTokens.weightMedium)
            .fontColor(SemanticColors.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text($r('app.string.save_continue')).fontSize(FontTokens.sizeBody).fontColor(SemanticColors.primary)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%')
    }.id('featured-continue-' + game.id).type(ButtonType.Normal)
      .width(compact ? 156 : undefined)
      .layoutWeight(compact ? 0 : 1)
      .padding(SpacingTokens.md).borderRadius(RadiusTokens.base).backgroundColor(SemanticColors.selectionSurface)
      .clickEffect(HarmonyMotion.press(this.getUIContext()))
      .accessibilityGroup(true).accessibilityText(resolveString($r('app.string.save_continue'), this.getUIContext().getHostContext()) + ' ' + resolveString(game.name, this.getUIContext().getHostContext()))
      .onClick(() => { this.onResumeGameClick(game); })
  }

  @Builder
  ContinueGames() {
    Column({ space: SpacingTokens.sm }) {
      Text($r('app.string.home_continue_title')).fontFamily(FontTokens.family)
        .fontSize($r('app.float.home_section_title_size')).fontWeight(FontTokens.weightSemibold)
        .fontColor(SemanticColors.textPrimary).width('100%')
      if (this.savedGames.length <= 2) {
        Row({ space: SpacingTokens.md }) {
          ForEach(this.savedGames, (game: GameInfo) => {
            this.ContinueCard(game, false)
          }, (game: GameInfo) => game.id)
        }.width('100%')
      } else {
        Scroll() {
          Row({ space: SpacingTokens.md }) {
            ForEach(this.savedGames, (game: GameInfo) => {
              this.ContinueCard(game, true)
            }, (game: GameInfo) => game.id)
          }
        }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
      }
    }.width('100%').padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal, top: SpacingTokens.sm })
  }

  @Builder
  FavoriteGames() {
    Column({ space: SpacingTokens.sm }) {
      Text($r('app.string.home_favorites')).fontFamily(FontTokens.family)
        .fontSize($r('app.float.home_section_title_size')).fontWeight(FontTokens.weightSemibold)
        .fontColor(SemanticColors.textPrimary).width('100%')
      Scroll() {
        Row({ space: SpacingTokens.md }) {
          ForEach(this.favoriteGames, (game: GameInfo) => {
            this.RecentGame(game)
          }, (game: GameInfo) => 'fav_' + game.id + '_' + game.playTimeMs.toString())
        }
      }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
    }.width('100%').padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal, top: SpacingTokens.md })
  }

  @Builder
  DailyChallengeCard() {
    Column() {
      Button() {
        Row({ space: SpacingTokens.md }) {
          if (this.dailyChallengeGame !== undefined) {
            Column() {
              Image(this.dailyChallengeGame.icon)
                .width(40).height(40).objectFit(ImageFit.Contain)
            }
            .width(48).height(48).borderRadius(RadiusTokens.md)
            .backgroundColor(SemanticColors.gameIconBackground).justifyContent(FlexAlign.Center)
          }
          Column({ space: SpacingTokens.xs }) {
            Row({ space: SpacingTokens.xs }) {
              Text($r('app.string.daily_challenge_title'))
                .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodyLarge)
                .fontWeight(FontTokens.weightBold).fontColor(SemanticColors.textPrimary)
              Text(this.dailyChallengeDate)
                .fontFamily(FontTokens.family).fontSize(FontTokens.sizeCaption)
                .fontColor(SemanticColors.textTertiary)
            }
            Text(this.dailyChallengeGame !== undefined
              ? (this.dailyChallengeTargetScore > 0
                ? $r('app.string.daily_challenge_desc_score', resolveString(this.dailyChallengeGame.name, this.getUIContext().getHostContext()), this.dailyChallengeTargetScore)
                : $r('app.string.daily_challenge_desc_win', resolveString(this.dailyChallengeGame.name, this.getUIContext().getHostContext())))
              : '')
              .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodySmall)
              .fontColor(SemanticColors.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.dailyChallengeStreak > 0) {
              Text($r('app.string.daily_challenge_streak_label', this.dailyChallengeStreak))
                .fontFamily(FontTokens.family).fontSize(FontTokens.sizeCaption)
                .fontColor(SemanticColors.warningText)
            }
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Text(this.dailyChallengeCompleted ? $r('app.string.daily_challenge_done') : $r('app.string.daily_challenge_play'))
            .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodySmall).fontWeight(FontWeight.Medium)
            .fontColor(this.dailyChallengeCompleted ? SemanticColors.successText : SemanticColors.textOnPrimary)
            .padding({ left: SpacingTokens.md, right: SpacingTokens.md, top: SpacingTokens.xs, bottom: SpacingTokens.xs })
            .borderRadius(RadiusTokens.full)
            .backgroundColor(this.dailyChallengeCompleted ? SemanticColors.surfaceHover : SemanticColors.primary)
        }.width('100%').padding(SpacingTokens.base)
      }
      .type(ButtonType.Normal).width('100%').padding(0)
      .backgroundColor(SemanticColors.selectionSurface).borderRadius(RadiusTokens.lg)
      .border({ width: 1, color: this.dailyChallengeCompleted ? SemanticColors.success : SemanticColors.primary })
      .clickEffect(HarmonyMotion.press(this.getUIContext()))
      .id('featured-daily-challenge')
      .onClick(() => { this.onDailyChallengeClick(); })
    }.width('100%').padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal, top: SpacingTokens.sm })
  }

  /** A compact greeting leaves the main screen to playable content. */
  @Builder
  Banner() {
    Row({ space: SpacingTokens.md }) {
      Text(this.encouragement).id('featured-daily-inspiration').layoutWeight(1)
        .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodyLarge).fontColor(SemanticColors.textSecondary)
      Image($r('app.media.brand_start_icon'))
        .width($r('app.float.home_greeting_icon_size')).height($r('app.float.home_greeting_icon_size'))
        .objectFit(ImageFit.Contain).borderRadius(RadiusTokens.sm).accessibilityLevel('no')
    }.width('100%').padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal,
      top: SpacingTokens.md, bottom: SpacingTokens.xs })
  }
}
