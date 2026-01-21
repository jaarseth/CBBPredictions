function sportsBettingLines()
% SPORTSBETTINGLINES - Fetches and analyzes sports betting lines for today
%
% This script uses The Odds API to fetch current betting lines and provides
% analysis including best odds, spreads, and potential value bets.
%
% Usage: sportsBettingLines()
%
% Requirements:
%   - Free API key from https://the-odds-api.com/ (1000 free requests/month)
%   - Internet connection

    % Configuration
    API_KEY = getApiKey();

    if isempty(API_KEY)
        error('API key not set. Get a free key at https://the-odds-api.com/ and update this script.');
    end

    % Available sports (common ones)
    sports = {
        'americanfootball_nfl', 'NFL Football';
        'americanfootball_ncaaf', 'College Football';
        'basketball_nba', 'NBA Basketball';
        'basketball_ncaab', 'College Basketball';
        'icehockey_nhl', 'NHL Hockey';
        'baseball_mlb', 'MLB Baseball';
        'soccer_epl', 'English Premier League';
        'soccer_usa_mls', 'MLS Soccer';
        'mma_mixed_martial_arts', 'UFC/MMA'
    };

    fprintf('\n========================================\n');
    fprintf('   SPORTS BETTING LINES ANALYZER\n');
    fprintf('   Date: %s\n', datestr(now, 'yyyy-mm-dd'));
    fprintf('========================================\n\n');

    % Fetch and display lines for each sport
    allGames = {};

    for i = 1:size(sports, 1)
        sportKey = sports{i, 1};
        sportName = sports{i, 2};

        try
            games = fetchOdds(API_KEY, sportKey);

            if ~isempty(games)
                fprintf('\n--- %s ---\n', sportName);
                displayGames(games);
                allGames = [allGames; games]; %#ok<AGROW>
            end
        catch ME
            % Skip sports with no games or errors
            if contains(ME.message, '404') || contains(ME.message, 'No games')
                continue;
            end
        end
    end

    if isempty(allGames)
        fprintf('No games found for today.\n');
        return;
    end

    % Analysis section
    fprintf('\n========================================\n');
    fprintf('          ANALYSIS & INSIGHTS\n');
    fprintf('========================================\n');

    analyzeOdds(allGames);
end

function apiKey = getApiKey()
    % Set your API key here or load from environment/file
    % Get a free key at: https://the-odds-api.com/

    apiKey = '08edf5ff90d668ba1ab24f3a13a17e0b';

    % Or try to load from file
    keyFile = fullfile(fileparts(mfilename('fullpath')), 'odds_api_key.txt');
    if isfile(keyFile)
        apiKey = strtrim(fileread(keyFile));
    end

    % Or try environment variable
    if isempty(apiKey)
        apiKey = getenv('ODDS_API_KEY');
    end
end

function games = fetchOdds(apiKey, sport)
    % Fetch odds from The Odds API

    baseUrl = 'https://api.the-odds-api.com/v4/sports/';

    url = sprintf('%s%s/odds/?apiKey=%s&regions=us&markets=h2h,spreads,totals&oddsFormat=american', ...
        baseUrl, sport, apiKey);

    options = weboptions('Timeout', 30, 'ContentType', 'json');

    try
        data = webread(url, options);
    catch ME
        if contains(ME.message, '404')
            games = {};
            return;
        end
        rethrow(ME);
    end

    if isempty(data)
        games = {};
        return;
    end

    % Parse games
    games = {};
    today = datestr(now, 'yyyy-mm-dd');

    for i = 1:length(data)
        game = data(i);

        % Check if game is today
        gameDate = game.commence_time(1:10);
        if ~strcmp(gameDate, today)
            % Include games within next 24 hours
            gameDateTime = datetime(game.commence_time, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss''Z''', 'TimeZone', 'UTC');
            gameDateTime.TimeZone = 'America/New_York';
            if gameDateTime > datetime('now', 'TimeZone', 'America/New_York') + days(1)
                continue;
            end
        end

        gameInfo = struct();
        gameInfo.id = game.id;
        gameInfo.sport = game.sport_title;
        gameInfo.homeTeam = game.home_team;
        gameInfo.awayTeam = game.away_team;
        gameInfo.startTime = game.commence_time;
        gameInfo.bookmakers = game.bookmakers;

        games{end+1} = gameInfo; %#ok<AGROW>
    end
end

function displayGames(games)
    for i = 1:length(games)
        game = games{i};

        % Parse time
        try
            gameTime = datetime(game.startTime, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss''Z''', 'TimeZone', 'UTC');
            gameTime.TimeZone = 'America/New_York';
            timeStr = datestr(gameTime, 'HH:MM PM');
        catch
            timeStr = 'TBD';
        end

        fprintf('\n%s @ %s (%s ET)\n', game.awayTeam, game.homeTeam, timeStr);

        if isempty(game.bookmakers)
            fprintf('  No odds available\n');
            continue;
        end

        % Get best odds from all bookmakers
        [bestH2H, bestSpread, bestTotal] = getBestOdds(game.bookmakers, game.homeTeam, game.awayTeam);

        % Display moneyline
        if ~isempty(bestH2H)
            fprintf('  Moneyline:\n');
            fprintf('    %s: %+d (%s)\n', game.awayTeam, bestH2H.awayOdds, bestH2H.awayBook);
            fprintf('    %s: %+d (%s)\n', game.homeTeam, bestH2H.homeOdds, bestH2H.homeBook);
        end

        % Display spread
        if ~isempty(bestSpread)
            fprintf('  Spread:\n');
            fprintf('    %s: %+.1f (%+d) [%s]\n', game.awayTeam, bestSpread.awaySpread, bestSpread.awayOdds, bestSpread.awayBook);
            fprintf('    %s: %+.1f (%+d) [%s]\n', game.homeTeam, bestSpread.homeSpread, bestSpread.homeOdds, bestSpread.homeBook);
        end

        % Display totals
        if ~isempty(bestTotal)
            fprintf('  Total: %.1f\n', bestTotal.total);
            fprintf('    Over: %+d (%s)\n', bestTotal.overOdds, bestTotal.overBook);
            fprintf('    Under: %+d (%s)\n', bestTotal.underOdds, bestTotal.underBook);
        end
    end
end

function [bestH2H, bestSpread, bestTotal] = getBestOdds(bookmakers, homeTeam, awayTeam)
    bestH2H = [];
    bestSpread = [];
    bestTotal = [];

    bestHomeML = -inf;
    bestAwayML = -inf;
    bestHomeSpreadOdds = -inf;
    bestAwaySpreadOdds = -inf;
    bestOverOdds = -inf;
    bestUnderOdds = -inf;

    for i = 1:length(bookmakers)
        book = bookmakers(i);
        bookName = book.title;

        for j = 1:length(book.markets)
            market = book.markets(j);

            switch market.key
                case 'h2h'
                    for k = 1:length(market.outcomes)
                        outcome = market.outcomes(k);
                        if strcmp(outcome.name, homeTeam)
                            if outcome.price > bestHomeML
                                bestHomeML = outcome.price;
                                bestH2H.homeOdds = outcome.price;
                                bestH2H.homeBook = bookName;
                            end
                        elseif strcmp(outcome.name, awayTeam)
                            if outcome.price > bestAwayML
                                bestAwayML = outcome.price;
                                bestH2H.awayOdds = outcome.price;
                                bestH2H.awayBook = bookName;
                            end
                        end
                    end

                case 'spreads'
                    for k = 1:length(market.outcomes)
                        outcome = market.outcomes(k);
                        if strcmp(outcome.name, homeTeam)
                            if outcome.price > bestHomeSpreadOdds
                                bestHomeSpreadOdds = outcome.price;
                                bestSpread.homeOdds = outcome.price;
                                bestSpread.homeSpread = outcome.point;
                                bestSpread.homeBook = bookName;
                            end
                        elseif strcmp(outcome.name, awayTeam)
                            if outcome.price > bestAwaySpreadOdds
                                bestAwaySpreadOdds = outcome.price;
                                bestSpread.awayOdds = outcome.price;
                                bestSpread.awaySpread = outcome.point;
                                bestSpread.awayBook = bookName;
                            end
                        end
                    end

                case 'totals'
                    for k = 1:length(market.outcomes)
                        outcome = market.outcomes(k);
                        if strcmp(outcome.name, 'Over')
                            if outcome.price > bestOverOdds
                                bestOverOdds = outcome.price;
                                bestTotal.overOdds = outcome.price;
                                bestTotal.total = outcome.point;
                                bestTotal.overBook = bookName;
                            end
                        elseif strcmp(outcome.name, 'Under')
                            if outcome.price > bestUnderOdds
                                bestUnderOdds = outcome.price;
                                bestTotal.underOdds = outcome.price;
                                if ~isfield(bestTotal, 'total')
                                    bestTotal.total = outcome.point;
                                end
                                bestTotal.underBook = bookName;
                            end
                        end
                    end
            end
        end
    end
end

function analyzeOdds(games)
    % Find arbitrage opportunities and value bets

    arbOpportunities = {};

    for i = 1:length(games)
        game = games{i};

        if isempty(game.bookmakers)
            continue;
        end

        % Check for arbitrage on moneyline
        [bestH2H, ~, ~] = getBestOdds(game.bookmakers, game.homeTeam, game.awayTeam);

        if ~isempty(bestH2H) && isfield(bestH2H, 'homeOdds') && isfield(bestH2H, 'awayOdds')
            arbPct = calculateArbitrage(bestH2H.homeOdds, bestH2H.awayOdds);

            if arbPct < 100
                fprintf('\n*** ARBITRAGE OPPORTUNITY ***\n');
                fprintf('%s @ %s\n', game.awayTeam, game.homeTeam);
                fprintf('Combined implied probability: %.2f%%\n', arbPct);
                fprintf('Potential profit margin: %.2f%%\n', 100 - arbPct);
                fprintf('Bet %s at %+d (%s)\n', game.awayTeam, bestH2H.awayOdds, bestH2H.awayBook);
                fprintf('Bet %s at %+d (%s)\n', game.homeTeam, bestH2H.homeOdds, bestH2H.homeBook);
            end
        end
    end

    % Summary statistics
    fprintf('\n--- Summary ---\n');
    fprintf('Total games today: %d\n', length(games));

    % Count by sport
    sportCounts = containers.Map();
    for i = 1:length(games)
        sport = games{i}.sport;
        if isKey(sportCounts, sport)
            sportCounts(sport) = sportCounts(sport) + 1;
        else
            sportCounts(sport) = 1;
        end
    end

    fprintf('\nGames by sport:\n');
    sports = keys(sportCounts);
    for i = 1:length(sports)
        fprintf('  %s: %d\n', sports{i}, sportCounts(sports{i}));
    end
end

function arbPct = calculateArbitrage(odds1, odds2)
    % Calculate combined implied probability for two-way market
    % If < 100%, arbitrage opportunity exists

    prob1 = americanToImplied(odds1);
    prob2 = americanToImplied(odds2);

    arbPct = (prob1 + prob2) * 100;
end

function prob = americanToImplied(odds)
    % Convert American odds to implied probability

    if odds > 0
        prob = 100 / (odds + 100);
    else
        prob = abs(odds) / (abs(odds) + 100);
    end
end
