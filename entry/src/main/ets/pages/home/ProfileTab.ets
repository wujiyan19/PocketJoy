/**
 * 我的 Tab — 用户卡片 + 最近玩过 + 数据统计 + 常玩游戏
 * 原先是 Index.ets 内的 @Builder，抽出后成为纯展示组件：
 * 统计总数与常玩顺序由父组件通过 @Param 传入，
 * 各行显示已持久化的实际开局次数。
 */
import { SemanticColors, FontTokens, RadiusTokens, SpacingTokens } from '../../common/DesignTokens';
import { GameInfo } from '../../common/GameConstants';
import { ProfileStatsCard } from '../../components/ProfileStatsCard';
import { HomeHeader } from '../../components/HomeHeader';
import { HarmonyMotion } from '../../common/HarmonyMotion';
import { resolveString } from '../../common/I18nUtils';
import { formatPlayTime } from '../../common/PlayTime';
import { AchievementItem } from '../../common/GameAchievements';
import { DailyCalendarCell, dailyChallengeMonthCells, dailyChallengeMonthCount, dailyChallengeMonthlyMedal } from '../../common/DailyChallenge';

export interface ProfileGameRank {
  game: GameInfo;
  starts: number;
}

@ComponentV2
export struct ProfileTab {
  /** 游戏总数（经典 + 益智） */
  @Param totalGames: number = 0;
  /** Recorded starts since the update; never compares unrelated score units. */
  @Param totalStarts: number = 0;
  /** 按真实开局次数排序的展示列表 */
  @Param rankedGames: ProfileGameRank[] = [];
  @Param recentGames: GameInfo[] = [];
  @Param playedGameCount: number = 0;
  @Param totalPlayTimeMs: number = 0;
  @Param streakDays: number = 0;
  @Param dailyCompletedDates: string[] = [];
  @Param dailyChallengeStreak: number = 0;
  @Param dailyChallengeTodayKey: string = '';
  @Param onStartDailyChallenge: () => void = () => {};
  @Param achievements: AchievementItem[] = [];
  @Param onGameClick: (game: GameInfo) => void = () => {};
  @Param onSettingsClick: () => void = () => {};

  calendarYear(): number {
    if (this.dailyChallengeTodayKey.length >= 10) { return Number(this.dailyChallengeTodayKey.slice(0, 4)); }
    return new Date().getFullYear();
  }

  calendarMonth0(): number {
    if (this.dailyChallengeTodayKey.length >= 10) { return Number(this.dailyChallengeTodayKey.slice(5, 7)) - 1; }
    return new Date().getMonth();
  }

  calendarRows(): DailyCalendarCell[][] {
    const cells: DailyCalendarCell[] = dailyChallengeMonthCells(
      this.calendarYear(), this.calendarMonth0(), this.dailyCompletedDates, this.dailyChallengeTodayKey);
    const rows: DailyCalendarCell[][] = [];
    for (let i: number = 0; i < cells.length; i += 7) {
      const slice: DailyCalendarCell[] = cells.slice(i, i + 7);
      while (slice.length < 7) { slice.push(new DailyCalendarCell(0, '', false, false, false)); }
      rows.push(slice);
    }
    return rows;
  }

  medalLabel(): Resource {
    const count: number = dailyChallengeMonthCount(this.dailyCompletedDates, this.calendarYear(), this.calendarMonth0());
    const tier: number = dailyChallengeMonthlyMedal(count);
    if (tier === 3) { return $r('app.string.daily_medal_gold'); }
    if (tier === 2) { return $r('app.string.daily_medal_silver'); }
    if (tier === 1) { return $r('app.string.daily_medal_bronze'); }
    return $r('app.string.daily_medal_none', 7 - count);
  }

  @Builder
  DailyCalendarCard() {
    Column({ space: SpacingTokens.sm }) {
      Row({ space: SpacingTokens.sm }) {
        SymbolGlyph($r('sys.symbol.star_fill')).fontSize(16).fontColor([SemanticColors.primary])
        Text($r('app.string.daily_calendar_title', this.calendarYear(), this.calendarMonth0() + 1))
          .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodyLarge)
          .fontWeight(FontTokens.weightSemibold).fontColor(SemanticColors.textPrimary).layoutWeight(1)
        Text(this.medalLabel()).fontFamily(FontTokens.family).fontSize(FontTokens.sizeCaption)
          .fontWeight(FontWeight.Medium).fontColor(SemanticColors.warningText)
      }.width('100%')
      Row({ space: SpacingTokens.sm }) {
        Text($r('app.string.daily_calendar_progress',
          dailyChallengeMonthCount(this.dailyCompletedDates, this.calendarYear(), this.calendarMonth0()),
          this.dailyChallengeStreak))
          .fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textSecondary).layoutWeight(1)
        Button($r('app.string.daily_challenge_play'), { type: ButtonType.Normal })
          .height(30).padding({ left: SpacingTokens.md, right: SpacingTokens.md })
          .fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textOnPrimary)
          .backgroundColor(SemanticColors.primary).borderRadius(RadiusTokens.full)
          .id('profile-daily-start')
          .onClick(() => { this.onStartDailyChallenge(); })
      }.width('100%')
      Row() {
        ForEach(['S', 'M', 'T', 'W', 'T', 'F', 'S'], (label: string, idx: number) => {
          Text(label).layoutWeight(1).textAlign(TextAlign.Center)
            .fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary)
        }, (label: string, idx: number) => idx.toString())
      }.width('100%')
      ForEach(this.calendarRows(), (row: DailyCalendarCell[], rowIdx: number) => {
        Row({ space: 2 }) {
          ForEach(row, (cell: DailyCalendarCell, colIdx: number) => {
            Stack() {
              if (cell.day > 0) {
                Text(cell.day.toString())
                  .fontSize(FontTokens.sizeCaption)
                  .fontWeight(cell.completed || cell.isToday ? FontWeight.Bold : FontWeight.Regular)
                  .fontColor(cell.completed ? SemanticColors.textOnPrimary :
                    cell.isFuture ? SemanticColors.textDisabled : SemanticColors.textPrimary)
              }
            }
            .layoutWeight(1).height(28).borderRadius(RadiusTokens.sm)
            .backgroundColor(cell.completed ? SemanticColors.primary :
              cell.day > 0 ? SemanticColors.surfaceHover : Color.Transparent)
            .border({ width: cell.isToday ? 1.5 : 0, color: SemanticColors.primary })
          }, (cell: DailyCalendarCell, colIdx: number) => rowIdx + '-' + colIdx + '-' + (cell.completed ? '1' : '0'))
        }.width('100%')
      }, (row: DailyCalendarCell[], rowIdx: number) => rowIdx.toString() + '-' + this.dailyCompletedDates.length)
    }
    .width('100%').padding(SpacingTokens.base).margin({ top: SpacingTokens.md })
    .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg)
    .id('profile-daily-calendar')
  }

  getTotalPlayTimeText(): string {
    return formatPlayTime(this.totalPlayTimeMs, this.getUIContext().getHostContext());
  }

  getLevelLabel(): Resource {
    const hours: number = this.totalPlayTimeMs / 3600000;
    if (hours >= 10) { return $r('app.string.profile_level_master'); }
    if (hours >= 5) { return $r('app.string.profile_level_expert'); }
    if (hours >= 1) { return $r('app.string.profile_level_player'); }
    return $r('app.string.profile_level_newbie');
  }

  getLevelColor(): Resource {
    if (this.totalPlayTimeMs >= 3600000) { return SemanticColors.primary; }
    return SemanticColors.textTertiary;
  }

  getRankColor(index: number): Resource {
    if (index === 0) { return SemanticColors.primary; }
    if (index === 1) { return SemanticColors.textSecondary; }
    if (index === 2) { return SemanticColors.textSecondary; }
    return SemanticColors.textTertiary;
  }

  getRankBgColor(index: number): Resource {
    if (index === 0) { return SemanticColors.surfaceHover; }
    if (index === 1) { return SemanticColors.surfaceHover; }
    if (index === 2) { return SemanticColors.surfaceHover; }
    return SemanticColors.bg;
  }

  build() {
    Column() {
      HomeHeader({ title: $r('app.string.tab_profile'), onSettingsClick: () => { this.onSettingsClick(); } })
      Scroll() {
        Column() {
          // 用户卡片
          Row() {
            Column() {
              SymbolGlyph($r('sys.symbol.person_fill'))
                .fontSize(36)
                .fontWeight(FontWeight.Medium)
                .fontColor([SemanticColors.textOnPrimary])
            }
            .width(64).height(64)
            .borderRadius(RadiusTokens.full)
            .backgroundColor(SemanticColors.primary)
            .justifyContent(FlexAlign.Center)

            Column() {
              Text($r('app.string.profile_player_name'))
                .fontFamily(FontTokens.family)
                .fontSize(FontTokens.sizeBodyLarge)
                .fontWeight(FontTokens.weightSemibold)
                .fontColor(SemanticColors.textPrimary)
              Row() {
                Text($r('app.string.profile_player_desc'))
                  .fontFamily(FontTokens.family)
                  .fontSize(FontTokens.sizeBody)
                  .fontColor(SemanticColors.textSecondary)
                Text(this.getLevelLabel())
                  .fontFamily(FontTokens.family)
                  .fontSize(FontTokens.sizeCaption)
                  .fontWeight(FontTokens.weightBold)
                  .fontColor(this.getLevelColor())
                  .padding({ left: SpacingTokens.sm, right: SpacingTokens.sm, top: SpacingTokens.xs, bottom: SpacingTokens.xs })
                  .borderRadius(RadiusTokens.full)
                  .backgroundColor(SemanticColors.surfaceHover)
                  .margin({ left: SpacingTokens.sm })
              }
              .margin({ top: SpacingTokens.xs })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: SpacingTokens.base })
          }
          .width('100%')
          .padding(SpacingTokens.base)
          .borderRadius(RadiusTokens.lg)
          .backgroundColor(SemanticColors.surface)
          .margin({ top: SpacingTokens.pageTop })

          // 最近玩过
          if (this.recentGames.length > 0) {
            Row() {
              SymbolGlyph($r('sys.symbol.clock'))
                .fontSize(16)
                .fontColor([SemanticColors.primary])
              Text($r('app.string.profile_recent_title'))
                .fontFamily(FontTokens.family)
                .fontSize($r('app.float.home_section_title_size'))
                .fontWeight(FontTokens.weightSemibold)
                .fontColor(SemanticColors.textPrimary)
                .margin({ left: SpacingTokens.sm })
            }
            .width('100%')
            .padding({ top: SpacingTokens.xl, bottom: SpacingTokens.md })

            Scroll() {
              Row({ space: SpacingTokens.md }) {
                ForEach(this.recentGames, (game: GameInfo) => {
                  Button() {
                    Column() {
                      Column() {
                        Image(game.icon)
                          .width(38).height(38)
                          .objectFit(ImageFit.Contain)
                      }
                      .width(44).height(44)
                      .borderRadius(RadiusTokens.md)
                      .backgroundColor(SemanticColors.gameIconBackground)
                      .justifyContent(FlexAlign.Center)

                      Text(game.name)
                        .fontFamily(FontTokens.family)
                        .fontSize(FontTokens.sizeBody)
                        .fontColor(SemanticColors.textSecondary)
                        .margin({ top: SpacingTokens.xs })
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .width(64)
                    .alignItems(HorizontalAlign.Center)
                  }
                  .id('profile_recent_' + game.id).type(ButtonType.Normal).padding(0)
                  .backgroundColor(Color.Transparent).clickEffect(HarmonyMotion.press(this.getUIContext(), true))
                  .accessibilityGroup(true).accessibilityText(resolveString(game.name, this.getUIContext().getHostContext()))
                  .accessibilityDescription($r('app.string.home_replay'))
                  .onClick(() => { this.onGameClick(game); })
                }, (game: GameInfo) => game.id)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
          }

          // 数据卡片
          GridRow({ gutter: { x: $r('app.float.home_grid_gap_horizontal'), y: $r('app.float.home_grid_gap_vertical') },
            columns: { xs: 2, sm: 2, md: 2, lg: 4 },
            breakpoints: { value: ['320vp', '600vp', '840vp'], reference: BreakpointsReference.ComponentSize } }) {
            GridCol() {
              ProfileStatsCard({ icon: $r('sys.symbol.square_grid_2x2'), title: $r('app.string.profile_stat_total'), value: '' + this.totalGames })
            }
            GridCol() {
              ProfileStatsCard({ icon: $r('sys.symbol.star_fill'), title: $r('app.string.profile_stat_collected'), value: '' + this.playedGameCount })
            }
            GridCol() {
              ProfileStatsCard({ icon: $r('sys.symbol.clock'), title: $r('app.string.profile_stat_play_time'), value: this.getTotalPlayTimeText() })
            }
            GridCol() {
              ProfileStatsCard({ icon: $r('sys.symbol.star_fill'), title: $r('app.string.profile_total_starts'), value: this.totalStarts.toString() })
            }
          }
          .width('100%')
          .padding({ top: SpacingTokens.xl })

          Row({ space: SpacingTokens.sm }) {
            SymbolGlyph($r('sys.symbol.bolt_fill')).fontSize(18).fontColor([SemanticColors.warning])
            Text($r('app.string.profile_stat_streak')).fontFamily(FontTokens.family)
              .fontSize(FontTokens.sizeBodyLarge).fontWeight(FontTokens.weightSemibold)
              .fontColor(SemanticColors.textPrimary).layoutWeight(1)
            Text($r('app.string.profile_streak_days', this.streakDays)).fontFamily(FontTokens.family)
              .fontSize(FontTokens.sizeBodyLarge).fontWeight(FontTokens.weightBold)
              .fontColor(this.streakDays > 0 ? SemanticColors.warningText : SemanticColors.textSecondary)
          }
          .width('100%').padding(SpacingTokens.base).margin({ top: SpacingTokens.md })
          .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg)

          this.DailyCalendarCard()

          if (this.achievements.length > 0) {
            Row() {
              SymbolGlyph($r('sys.symbol.checkmark_circle')).fontSize(18).fontColor([SemanticColors.primary])
              Text($r('app.string.profile_achievements_title')).fontFamily(FontTokens.family)
                .fontSize($r('app.float.home_section_title_size')).fontWeight(FontTokens.weightSemibold)
                .fontColor(SemanticColors.textPrimary).margin({ left: SpacingTokens.sm }).layoutWeight(1)
              Text($r('app.string.profile_achievements_progress',
                this.achievements.filter((a: AchievementItem): boolean => a.unlocked).length,
                this.achievements.length))
                .fontSize(FontTokens.sizeBody).fontColor(SemanticColors.textSecondary)
            }.width('100%').padding({ top: SpacingTokens.xl, bottom: SpacingTokens.md })

            GridRow({
              gutter: { x: $r('app.float.home_grid_gap_horizontal'), y: $r('app.float.home_grid_gap_vertical') },
              columns: { xs: 2, sm: 4, md: 4, lg: 8 },
              breakpoints: { value: ['320vp', '600vp', '840vp'], reference: BreakpointsReference.ComponentSize }
            }) {
              ForEach(this.achievements, (item: AchievementItem) => {
                GridCol({ span: { xs: 2, sm: 2, md: 2, lg: 2 } }) {
                  Column({ space: SpacingTokens.xs }) {
                    Row({ space: SpacingTokens.xs }) {
                      SymbolGlyph(item.unlocked ? $r('sys.symbol.checkmark_circle') : $r('sys.symbol.lock'))
                        .fontSize(16)
                        .fontColor([item.unlocked ? SemanticColors.successText : SemanticColors.textDisabled])
                      Text(item.title).fontSize(FontTokens.sizeBody).fontWeight(FontTokens.weightMedium)
                        .fontColor(item.unlocked ? SemanticColors.textPrimary : SemanticColors.textSecondary)
                        .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    }.width('100%')
                    Text(item.desc).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary)
                      .width('100%').maxLines(2)
                    Progress({ value: item.progress, total: item.target, type: ProgressType.Linear })
                      .width('100%').color(item.unlocked ? SemanticColors.success : SemanticColors.primary)
                  }
                  .width('100%').padding(SpacingTokens.md).borderRadius(RadiusTokens.lg)
                  .backgroundColor(item.unlocked ? SemanticColors.selectionSurface : SemanticColors.surface)
                  .alignItems(HorizontalAlign.Start)
                }
              }, (item: AchievementItem) => item.id + '_' + item.progress.toString())
            }.width('100%')
          }

          Row() {
            SymbolGlyph($r('sys.symbol.star_fill'))
              .fontSize(18)
              .fontColor([SemanticColors.primary])
            Text($r('app.string.profile_ranking_title'))
              .fontFamily(FontTokens.family)
              .fontSize($r('app.float.home_section_title_size'))
              .fontWeight(FontTokens.weightSemibold)
              .fontColor(SemanticColors.textPrimary)
              .margin({ left: SpacingTokens.sm })
          }
          .width('100%')
          .padding({ top: SpacingTokens.xl, bottom: SpacingTokens.md })

          Text($r('app.string.profile_start_count_note')).fontFamily(FontTokens.family).fontSize(FontTokens.sizeBody)
            .fontColor(SemanticColors.textSecondary).width('100%').padding({ bottom: SpacingTokens.sm })
          Column() {
            if (this.rankedGames.length === 0) {
              Text($r('app.string.profile_frequent_empty')).fontSize(FontTokens.sizeBodyLarge)
                .fontColor(SemanticColors.textSecondary).width('100%').padding(SpacingTokens.base)
            }
            ForEach(this.rankedGames,
              (rank: ProfileGameRank, index: number) => {
                Button() {
                  Row() {
                    Column() {
                      Text('' + (index + 1))
                        .fontFamily(FontTokens.family)
                        .fontSize(FontTokens.sizeBodySmall)
                        .fontWeight(FontTokens.weightBold)
                        .fontColor(this.getRankColor(index))
                    }
                    .width(28).height(28)
                    .borderRadius(RadiusTokens.full)
                    .backgroundColor(this.getRankBgColor(index))
                    .justifyContent(FlexAlign.Center)

                    Column() {
                      Image(rank.game.icon)
                        .width(32).height(32)
                        .objectFit(ImageFit.Contain)
                    }
                    .width(36).height(36)
                    .borderRadius(RadiusTokens.md)
                    .backgroundColor(SemanticColors.gameIconBackground)
                    .justifyContent(FlexAlign.Center)
                    .margin({ left: SpacingTokens.sm })

                    Text(rank.game.name)
                      .fontFamily(FontTokens.family)
                      .fontSize(FontTokens.sizeBody)
                      .fontColor(SemanticColors.textPrimary)
                      .layoutWeight(1)
                      .margin({ left: SpacingTokens.sm })
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text($r('app.string.profile_play_count', rank.starts))
                      .fontFamily(FontTokens.family)
                      .fontSize(FontTokens.sizeBody)
                      .fontWeight(FontTokens.weightBold)
                      .fontColor(SemanticColors.primary)
                      .layoutWeight(1)
                      .textAlign(TextAlign.End)
                  }
                  .width('100%')
                  .padding({ left: SpacingTokens.base, right: SpacingTokens.base,
                    top: SpacingTokens.sm, bottom: SpacingTokens.sm })
                  .constraintSize({ minHeight: $r('app.float.home_settings_row_min_height') })
                }
                .id('profile_rank_' + rank.game.id).width('100%').type(ButtonType.Normal).padding(0)
                .backgroundColor(Color.Transparent).clickEffect(HarmonyMotion.press(this.getUIContext(), true))
                .accessibilityGroup(true).accessibilityDescription($r('app.string.home_replay'))
                .onClick(() => { this.onGameClick(rank.game); })
                if (index < this.rankedGames.length - 1) {
                  Row() {
                    Row().height($r('app.float.home_group_divider_height'))
                      .layoutWeight(1).backgroundColor(SemanticColors.divider)
                  }.width('100%').padding({ left: SpacingTokens.base, right: SpacingTokens.base })
                }
              }, (rank: ProfileGameRank, index: number) => rank.game.id + '_' + rank.starts.toString() + '_' + index.toString())
          }
          .width('100%')
          .backgroundColor(SemanticColors.surface)
          .borderRadius(RadiusTokens.lg)
          .renderGroup(true)
          .transition(HarmonyMotion.content(this.getUIContext()))
        }
        .width('100%')
        .padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal, bottom: $r('app.float.home_tab_content_inset') })
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(SemanticColors.bg)
  }

}
