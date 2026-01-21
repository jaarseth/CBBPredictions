#!/usr/bin/env python3
"""
Fetch historical Bart Torvik data for entire season
Gets every game and result for Power 5 teams
"""

import json
import csv
import os
from urllib.request import urlopen, Request
from datetime import datetime

def get_season():
    now = datetime.now()
    return now.year + 1 if now.month >= 10 else now.year

def fetch_all_games(season):
    """Fetch all games for the season from Torvik"""
    url = f"https://barttorvik.com/getgamestats.php?year={season}"
    headers = {'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120.0.0.0'}
    print(f"Fetching: {url}")
    req = Request(url, headers=headers)
    with urlopen(req, timeout=120) as response:
        return json.loads(response.read().decode('utf-8'))

def parse_result(result_str):
    """Parse 'W, 85-72' or 'L, 96-62' into scores"""
    try:
        parts = result_str.split(', ')
        outcome = parts[0]  # W or L
        scores = parts[1].split('-')
        team_score = int(scores[0])
        opp_score = int(scores[1])
        return outcome, team_score, opp_score
    except:
        return None, None, None

def main():
    print("=" * 60)
    print("  TORVIK SEASON DATA FETCHER")
    print("=" * 60)

    season = get_season()
    print(f"\nFetching {season} season data...\n")

    power5_confs = {'SEC', 'B10', 'B12', 'ACC', 'BE'}

    # Fetch all games
    all_games = fetch_all_games(season)
    print(f"Total games in database: {len(all_games)}")

    # Parse and filter to Power 5 vs Power 5 games
    # Game structure:
    # [0]=date, [2]=team, [3]=team_conf, [4]=opponent, [5]=location,
    # [6]=result, [7]=tempo, [20]=opp_conf, [21]=opp_rank, [23]=team_rank
    # [27]=predicted_margin, [28]=win_prob

    games = []
    seen = set()  # Avoid duplicates (each game appears twice, once per team)

    for g in all_games:
        try:
            date = g[0]
            team = g[2]
            team_conf = g[3]
            opponent = g[4]
            location = g[5]  # H, A, or N
            result = g[6]
            tempo = g[7]
            opp_conf = g[20]
            opp_rank = g[21] if g[21] else 999
            team_rank = g[23] if g[23] else 999
            pred_margin = g[27] if g[27] else 0
            win_prob = g[28] if g[28] else 0.5

            # Only Power 5 vs Power 5
            if team_conf not in power5_confs or opp_conf not in power5_confs:
                continue

            # Create unique game ID to avoid duplicates
            game_id = f"{date}_{min(team, opponent)}_{max(team, opponent)}"
            if game_id in seen:
                continue
            seen.add(game_id)

            outcome, team_score, opp_score = parse_result(result)
            if outcome is None:
                continue

            # Determine home/away teams and scores
            if location == 'H':
                home_team, away_team = team, opponent
                home_score, away_score = team_score, opp_score
                home_rank, away_rank = team_rank, opp_rank
                home_conf, away_conf = team_conf, opp_conf
            elif location == 'A':
                home_team, away_team = opponent, team
                home_score, away_score = opp_score, team_score
                home_rank, away_rank = opp_rank, team_rank
                home_conf, away_conf = opp_conf, team_conf
            else:
                # Neutral site - treat first team as "home" for consistency
                home_team, away_team = team, opponent
                home_score, away_score = team_score, opp_score
                home_rank, away_rank = team_rank, opp_rank
                home_conf, away_conf = team_conf, opp_conf

            games.append({
                'date': date,
                'away_team': away_team,
                'home_team': home_team,
                'away_score': away_score,
                'home_score': home_score,
                'away_rank': away_rank,
                'home_rank': home_rank,
                'away_conf': away_conf,
                'home_conf': home_conf,
                'tempo': tempo,
                'location': location,
                'pred_margin': pred_margin,
                'win_prob': win_prob
            })

        except Exception as e:
            continue

    # Sort by date
    games.sort(key=lambda x: datetime.strptime(x['date'], '%m/%d/%y'))

    print(f"Power 5 vs Power 5 games: {len(games)}")

    # Save to CSV
    script_dir = os.path.dirname(os.path.abspath(__file__))
    csv_path = os.path.join(script_dir, f'season_games_{season}.csv')

    with open(csv_path, 'w', newline='') as f:
        fieldnames = ['date', 'away_team', 'home_team', 'away_score', 'home_score',
                      'away_rank', 'home_rank', 'away_conf', 'home_conf',
                      'tempo', 'location', 'pred_margin', 'win_prob']
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(games)

    print(f"\nSaved to: {csv_path}")

    # Show sample
    print("\n--- Sample Games ---")
    print(f"{'Date':<10} {'Away':<20} {'Home':<20} {'Score':<10} {'Location'}")
    print("-" * 75)
    for g in games[:15]:
        score = f"{g['away_score']}-{g['home_score']}"
        print(f"{g['date']:<10} {g['away_team'][:19]:<20} {g['home_team'][:19]:<20} {score:<10} {g['location']}")

    # Show by date summary
    print("\n--- Games by Month ---")
    from collections import Counter
    months = Counter()
    for g in games:
        month = g['date'].split('/')[0]
        months[month] += 1
    for m in sorted(months.keys(), key=int):
        print(f"  Month {m}: {months[m]} games")

if __name__ == "__main__":
    main()
