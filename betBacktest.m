function betBacktest(varargin)
% BETBACKTEST - Backtest yesterday's games with full analysis
%
% Runs the complete prediction model on yesterday's games, fetches actual
% scores from ESPN, and shows how the model performed.
%
% Usage:
%   betBacktest()          - Analyze yesterday's games and show results
%   betBacktest('summary') - Show all-time summary

    if nargin > 0 && strcmpi(varargin{1}, 'summary')
        showAllTimeSummary();
        return;
    end

    yesterday = datestr(now - 1, 'yyyy-mm-dd');

    fprintf('\n============================================\n');
    fprintf('   BACKTEST: %s\n', yesterday);
    fprintf('============================================\n\n');

    % Step 1: Load efficiency data
    fprintf('Loading team efficiency data...\n');
    teamData = loadEfficiencyData();

    if isempty(teamData)
        fprintf('Could not load efficiency data.\n');
        return;
    end

    fprintf('Loaded %d teams\n\n', length(teamData));

    % Step 2: Fetch yesterday's completed games from ESPN
    fprintf('Fetching yesterday''s games from ESPN...\n');
    games = fetchYesterdaysGames();

    if isempty(games)
        fprintf('No completed games found for yesterday.\n');
        return;
    end

    fprintf('Found %d completed games\n\n', length(games));

    % Step 3: Fetch betting lines from The Odds API
    fprintf('Fetching betting lines...\n');
    apiKey = '08edf5ff90d668ba1ab24f3a13a17e0b';
    oddsData = fetchYesterdaysOdds(apiKey);

    % Also check prediction log as fallback/supplement
    logFile = fullfile(fileparts(mfilename('fullpath')), 'betPredictionLog.mat');
    if isfile(logFile)
        saved = load(logFile);
        allPreds = saved.predictions;
        loggedPreds = allPreds(strcmp({allPreds.date}, yesterday));

        % Add logged predictions to odds data if not already there
        for p = 1:length(loggedPreds)
            found = false;
            for o = 1:length(oddsData)
                if contains(lower(oddsData(o).homeTeam), lower(getShortName(loggedPreds(p).homeTeam)))
                    % Update with logged data if API didn't have it
                    if isnan(oddsData(o).spread)
                        oddsData(o).spread = loggedPreds(p).bettingSpread;
                    end
                    if isnan(oddsData(o).total)
                        oddsData(o).total = loggedPreds(p).bettingTotal;
                    end
                    found = true;
                    break;
                end
            end
            if ~found
                idx = length(oddsData) + 1;
                oddsData(idx).homeTeam = loggedPreds(p).homeTeam;
                oddsData(idx).awayTeam = loggedPreds(p).awayTeam;
                oddsData(idx).spread = loggedPreds(p).bettingSpread;
                oddsData(idx).total = loggedPreds(p).bettingTotal;
            end
        end
    end

    % Count games with valid odds
    validOdds = 0;
    for o = 1:length(oddsData)
        if ~isnan(oddsData(o).spread)
            validOdds = validOdds + 1;
        end
    end
    fprintf('Found betting lines for %d games\n\n', validOdds)

    % Step 4: Analyze each Power 5 game
    fprintf('============================================\n');
    fprintf('       GAME-BY-GAME RESULTS\n');
    fprintf('============================================\n');

    results = struct('date', {}, 'awayTeam', {}, 'homeTeam', {}, ...
                    'predictedSpread', {}, 'actualSpread', {}, ...
                    'predictedTotal', {}, 'actualTotal', {}, ...
                    'bettingSpread', {}, 'bettingTotal', {}, ...
                    'spreadCorrect', {}, 'totalCorrect', {}, ...
                    'spreadWin', {}, 'totalWin', {}, ...
                    'confidence', {});

    for i = 1:length(games)
        game = games{i};

        % Find teams in efficiency database
        homeIdx = findTeamIndex(game.homeTeam, teamData);
        awayIdx = findTeamIndex(game.awayTeam, teamData);

        if isempty(homeIdx) || isempty(awayIdx)
            continue;  % Skip non-Power 5 games
        end

        homeTeam = teamData(homeIdx);
        awayTeam = teamData(awayIdx);

        % Run prediction model
        [predictedSpread, predictedTotal] = predictGame(homeTeam, awayTeam);

        % Get actual results
        actualSpread = game.homeScore - game.awayScore;  % Positive = home won by X
        actualTotal = game.homeScore + game.awayScore;

        % Find betting lines for this game from The Odds API
        bettingSpread = NaN;
        bettingTotal = NaN;
        confidence = 'N/A';

        for j = 1:length(oddsData)
            if (contains(lower(oddsData(j).awayTeam), lower(getShortName(game.awayTeam))) || ...
                contains(lower(getShortName(game.awayTeam)), lower(getShortName(oddsData(j).awayTeam)))) && ...
               (contains(lower(oddsData(j).homeTeam), lower(getShortName(game.homeTeam))) || ...
                contains(lower(getShortName(game.homeTeam)), lower(getShortName(oddsData(j).homeTeam))))
                bettingSpread = oddsData(j).spread;
                bettingTotal = oddsData(j).total;
                break;
            end
        end

        % Determine confidence based on edge
        if ~isnan(bettingSpread)
            spreadEdge = abs(predictedSpread - bettingSpread);
            if spreadEdge >= 4
                confidence = 'High';
            elseif spreadEdge >= 3
                confidence = 'Medium';
            else
                confidence = 'Low';
            end
        end

        % Store result
        idx = length(results) + 1;
        results(idx).date = yesterday;
        results(idx).awayTeam = game.awayTeam;
        results(idx).homeTeam = game.homeTeam;
        results(idx).awayScore = game.awayScore;
        results(idx).homeScore = game.homeScore;
        results(idx).predictedSpread = predictedSpread;
        results(idx).actualSpread = actualSpread;
        results(idx).predictedTotal = predictedTotal;
        results(idx).actualTotal = actualTotal;
        results(idx).bettingSpread = bettingSpread;
        results(idx).bettingTotal = bettingTotal;
        results(idx).confidence = confidence;

        % Did model pick the right side?
        % Model spread: negative = home favored
        % If model said home -5 and actual was home -10, model was right (home covered)
        if ~isnan(bettingSpread)
            % Betting spread from perspective of home team
            % If betting spread is -5, home favored by 5
            % Model likes home if predictedSpread < bettingSpread (more negative)
            modelLikesHome = predictedSpread < bettingSpread;

            if modelLikesHome
                % Bet home team to cover
                homeCovered = actualSpread > bettingSpread;
                results(idx).spreadWin = homeCovered;
                results(idx).spreadBet = sprintf('%s %.1f', getShortName(game.homeTeam), bettingSpread);
            else
                % Bet away team to cover
                awayCovered = actualSpread < bettingSpread;
                results(idx).spreadWin = awayCovered;
                results(idx).spreadBet = sprintf('%s %.1f', getShortName(game.awayTeam), -bettingSpread);
            end

            % Total bet
            if predictedTotal > bettingTotal + 3
                results(idx).totalWin = actualTotal > bettingTotal;
                results(idx).totalBet = sprintf('OVER %.1f', bettingTotal);
            elseif predictedTotal < bettingTotal - 3
                results(idx).totalWin = actualTotal < bettingTotal;
                results(idx).totalBet = sprintf('UNDER %.1f', bettingTotal);
            else
                results(idx).totalWin = false;
                results(idx).totalBet = 'No bet';
            end
        else
            results(idx).spreadWin = false;
            results(idx).totalWin = false;
            results(idx).spreadBet = 'N/A';
            results(idx).totalBet = 'N/A';
        end

        % Model accuracy (regardless of betting line)
        results(idx).spreadCorrect = (predictedSpread < 0 && actualSpread > 0) || ...
                                     (predictedSpread > 0 && actualSpread < 0) || ...
                                     (sign(predictedSpread) == sign(actualSpread));
        results(idx).totalCorrect = abs(predictedTotal - actualTotal) < 10;

        % Display
        fprintf('\n%s @ %s\n', game.awayTeam, game.homeTeam);
        fprintf('  Final: %d-%d\n', game.awayScore, game.homeScore);
        fprintf('  Model Spread: %s %+.1f | Actual: %s %+.1f\n', ...
            game.homeTeam, -predictedSpread, game.homeTeam, -actualSpread);
        fprintf('  Model Total: %.1f | Actual: %d\n', predictedTotal, actualTotal);

        if ~isnan(bettingSpread)
            fprintf('  Bet Line: %s %.1f | Result: %s\n', ...
                game.homeTeam, bettingSpread, ...
                ternary(results(idx).spreadWin, 'WIN', 'LOSS'));
            if ~strcmp(results(idx).totalBet, 'No bet')
                fprintf('  Total Bet: %s | Result: %s\n', ...
                    results(idx).totalBet, ternary(results(idx).totalWin, 'WIN', 'LOSS'));
            end
            fprintf('  Confidence: %s\n', confidence);
        end
    end

    % Step 5: Show summary
    if isempty(results)
        fprintf('\nNo Power 5 games found for yesterday.\n');
        return;
    end

    fprintf('\n============================================\n');
    fprintf('       YESTERDAY''S SUMMARY\n');
    fprintf('============================================\n\n');

    fprintf('Power 5 games analyzed: %d\n\n', length(results));

    % Model accuracy (picking winners)
    correctPicks = sum([results.spreadCorrect]);
    fprintf('MODEL ACCURACY:\n');
    fprintf('  Correct side picks: %d/%d (%.1f%%)\n', ...
        correctPicks, length(results), 100*correctPicks/length(results));

    % Betting results (if we had lines)
    bettedGames = results(~isnan([results.bettingSpread]));
    if ~isempty(bettedGames)
        fprintf('\nBETTING RESULTS (vs logged lines):\n');

        spreadWins = sum([bettedGames.spreadWin]);
        spreadTotal = length(bettedGames);
        fprintf('  Spreads: %d-%d (%.1f%%)\n', spreadWins, spreadTotal - spreadWins, 100*spreadWins/spreadTotal);

        % ROI at -110
        roi = 100 * (spreadWins * (100/110) - (spreadTotal - spreadWins)) / spreadTotal;
        fprintf('  ROI: %+.1f%%\n', roi);

        % Total bets
        totalBets = bettedGames(~strcmp({bettedGames.totalBet}, 'No bet'));
        if ~isempty(totalBets)
            totalWins = sum([totalBets.totalWin]);
            fprintf('  Totals: %d-%d (%.1f%%)\n', totalWins, length(totalBets) - totalWins, 100*totalWins/length(totalBets));
        end

        % By confidence
        fprintf('\nBY CONFIDENCE:\n');
        for conf = {'High', 'Medium', 'Low'}
            confGames = bettedGames(strcmp({bettedGames.confidence}, conf{1}));
            if ~isempty(confGames)
                wins = sum([confGames.spreadWin]);
                total = length(confGames);
                fprintf('  %s: %d-%d (%.1f%%)\n', conf{1}, wins, total - wins, 100*wins/total);
            end
        end
    else
        fprintf('\nNo logged betting lines found for yesterday.\n');
        fprintf('Run cbbAnalyzer before games start to log predictions.\n');
    end

    % Save results for tracking
    saveBacktestResults(results);
end

function teamData = loadEfficiencyData()
    % Load efficiency data from CSV

    csvFile = fullfile(fileparts(mfilename('fullpath')), 'cbb_efficiency_data.csv');
    cacheFile = fullfile(fileparts(mfilename('fullpath')), 'cbb_efficiency_cache.mat');

    % Try cache first
    if isfile(cacheFile)
        cached = load(cacheFile);
        if isfield(cached, 'teamData') && ~isempty(cached.teamData)
            teamData = cached.teamData;
            return;
        end
    end

    % Load from CSV
    if ~isfile(csvFile)
        teamData = [];
        return;
    end

    teamData = struct('name', {}, 'adjO', {}, 'adjD', {}, 'adjT', {}, ...
                      'conference', {}, 'sos', {}, 'luck', {}, 'rank', {});

    try
        data = readtable(csvFile, 'TextType', 'string');
        power5 = {'SEC', 'B10', 'B12', 'ACC', 'BE'};

        for i = 1:height(data)
            conf = char(data.Conf(i));
            if ~any(strcmp(conf, power5))
                continue;
            end

            idx = length(teamData) + 1;
            teamData(idx).name = char(data.Team(i));
            teamData(idx).conference = conf;
            teamData(idx).adjO = data.AdjO(i);
            teamData(idx).adjD = data.AdjD(i);
            teamData(idx).adjT = data.AdjT(i);
            teamData(idx).rank = data.Rank(i);

            if ismember('SOS', data.Properties.VariableNames)
                teamData(idx).sos = data.SOS(i);
            else
                teamData(idx).sos = 6.5;
            end

            if ismember('Luck', data.Properties.VariableNames)
                teamData(idx).luck = data.Luck(i);
            else
                teamData(idx).luck = 0;
            end
        end
    catch
        teamData = [];
    end
end

function oddsData = fetchYesterdaysOdds(apiKey)
    % Fetch betting lines for yesterday's games from The Odds API

    oddsData = struct('homeTeam', {}, 'awayTeam', {}, 'spread', {}, 'total', {});

    try
        % Try historical odds endpoint
        yesterday = datestr(now - 1, 'yyyy-mm-ddT12:00:00Z');
        url = sprintf('https://api.the-odds-api.com/v4/historical/sports/basketball_ncaab/odds/?apiKey=%s&regions=us&markets=spreads,totals&oddsFormat=american&date=%s', ...
            apiKey, yesterday);

        options = weboptions('Timeout', 30, 'ContentType', 'json');
        response = webread(url, options);

        % Check if we got data
        if isfield(response, 'data') && ~isempty(response.data)
            data = response.data;

            for i = 1:length(data)
                game = data(i);

                idx = length(oddsData) + 1;
                oddsData(idx).homeTeam = game.home_team;
                oddsData(idx).awayTeam = game.away_team;
                oddsData(idx).spread = NaN;
                oddsData(idx).total = NaN;

                if isfield(game, 'bookmakers') && ~isempty(game.bookmakers)
                    book = game.bookmakers(1);
                    for j = 1:length(book.markets)
                        market = book.markets(j);
                        if strcmp(market.key, 'spreads')
                            for k = 1:length(market.outcomes)
                                if strcmp(market.outcomes(k).name, game.home_team)
                                    oddsData(idx).spread = market.outcomes(k).point;
                                end
                            end
                        elseif strcmp(market.key, 'totals')
                            oddsData(idx).total = market.outcomes(1).point;
                        end
                    end
                end
            end
        end
    catch ME
        % Historical endpoint might require paid plan, try scores endpoint
        try
            url = sprintf('https://api.the-odds-api.com/v4/sports/basketball_ncaab/scores/?apiKey=%s&daysFrom=1', apiKey);
            options = weboptions('Timeout', 30, 'ContentType', 'json');
            data = webread(url, options);

            % Scores endpoint doesn't have odds, but we can match games
            % and try to get odds from the regular odds endpoint for any still listed
            for i = 1:length(data)
                if data(i).completed
                    idx = length(oddsData) + 1;
                    oddsData(idx).homeTeam = data(i).home_team;
                    oddsData(idx).awayTeam = data(i).away_team;
                    oddsData(idx).spread = NaN;
                    oddsData(idx).total = NaN;
                end
            end

            % Try to get any remaining odds from live endpoint
            url2 = sprintf('https://api.the-odds-api.com/v4/sports/basketball_ncaab/odds/?apiKey=%s&regions=us&markets=spreads,totals', apiKey);
            liveData = webread(url2, options);

            for i = 1:length(liveData)
                game = liveData(i);
                % Check if this game is in our list
                for j = 1:length(oddsData)
                    if (contains(lower(game.home_team), lower(getShortName(oddsData(j).homeTeam))) || ...
                        contains(lower(oddsData(j).homeTeam), lower(getShortName(game.home_team))))
                        if isfield(game, 'bookmakers') && ~isempty(game.bookmakers)
                            book = game.bookmakers(1);
                            for k = 1:length(book.markets)
                                market = book.markets(k);
                                if strcmp(market.key, 'spreads')
                                    for m = 1:length(market.outcomes)
                                        if strcmp(market.outcomes(m).name, game.home_team)
                                            oddsData(j).spread = market.outcomes(m).point;
                                        end
                                    end
                                elseif strcmp(market.key, 'totals')
                                    oddsData(j).total = market.outcomes(1).point;
                                end
                            end
                        end
                    end
                end
            end
        catch
            % Could not fetch odds
        end
    end
end

function games = fetchYesterdaysGames()
    % Fetch yesterday's completed games from ESPN

    games = {};

    try
        yesterday = datestr(now - 1, 'yyyymmdd');
        url = sprintf('https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard?dates=%s', yesterday);
        options = weboptions('Timeout', 30, 'ContentType', 'json');
        data = webread(url, options);

        if ~isfield(data, 'events') || isempty(data.events)
            return;
        end

        for i = 1:length(data.events)
            event = data.events(i);

            % Only completed games
            if ~isfield(event, 'status') || ~strcmp(event.status.type.name, 'STATUS_FINAL')
                continue;
            end

            if ~isfield(event, 'competitions') || isempty(event.competitions)
                continue;
            end

            comp = event.competitions(1);
            if ~isfield(comp, 'competitors') || length(comp.competitors) < 2
                continue;
            end

            game = struct();

            for j = 1:length(comp.competitors)
                team = comp.competitors(j);
                teamName = team.team.displayName;
                teamScore = str2double(team.score);

                if strcmp(team.homeAway, 'home')
                    game.homeTeam = teamName;
                    game.homeScore = teamScore;
                else
                    game.awayTeam = teamName;
                    game.awayScore = teamScore;
                end
            end

            if isfield(game, 'homeTeam') && isfield(game, 'awayTeam')
                games{end+1} = game; %#ok<AGROW>
            end
        end
    catch ME
        fprintf('ESPN fetch error: %s\n', ME.message);
    end
end

function [predictedSpread, predictedTotal] = predictGame(homeTeam, awayTeam)
    % Run prediction model on a game

    nationalAvg = 100.0;

    % Base efficiency calculation
    expectedTempo = (homeTeam.adjT + awayTeam.adjT) / 2;
    homePts = (homeTeam.adjO * awayTeam.adjD / nationalAvg) * expectedTempo / 100;
    awayPts = (awayTeam.adjO * homeTeam.adjD / nationalAvg) * expectedTempo / 100;

    % Home court advantage
    homePts = homePts + 1.75;
    awayPts = awayPts - 1.75;

    % SOS adjustment
    if isfield(homeTeam, 'sos') && isfield(awayTeam, 'sos')
        sosDiff = homeTeam.sos - awayTeam.sos;
        sosAdj = sosDiff * 4;
        sosAdj = max(-2, min(2, sosAdj));
        homePts = homePts + sosAdj / 2;
        awayPts = awayPts - sosAdj / 2;
    end

    % Luck regression
    if isfield(homeTeam, 'luck') && isfield(awayTeam, 'luck')
        homePts = homePts - homeTeam.luck * 0.6;
        awayPts = awayPts - awayTeam.luck * 0.6;
    end

    % Conference adjustment
    confStrength = containers.Map(...
        {'SEC', 'B10', 'B12', 'ACC', 'BE'}, ...
        {1.5, 1.2, 1.3, 0.8, 0.6});

    if ~strcmp(homeTeam.conference, awayTeam.conference)
        homeBonus = 0;
        awayBonus = 0;
        if isKey(confStrength, homeTeam.conference)
            homeBonus = confStrength(homeTeam.conference);
        end
        if isKey(confStrength, awayTeam.conference)
            awayBonus = confStrength(awayTeam.conference);
        end
        confDiff = homeBonus - awayBonus;
        homePts = homePts + confDiff * 0.5;
        awayPts = awayPts - confDiff * 0.5;
    end

    % Rank bonus
    if homeTeam.rank <= 10
        homePts = homePts + 0.6;
    elseif homeTeam.rank <= 25
        homePts = homePts + 0.3;
    end

    if awayTeam.rank <= 10
        awayPts = awayPts + 0.6;
    elseif awayTeam.rank <= 25
        awayPts = awayPts + 0.3;
    end

    predictedSpread = awayPts - homePts;  % Negative = home favored
    predictedTotal = homePts + awayPts;
end

function idx = findTeamIndex(teamName, teamData)
    % Find team in database

    idx = [];
    teamName = lower(strtrim(teamName));

    % Remove mascot names
    teamName = regexprep(teamName, '\s+(wildcats|badgers|wolverines|bulldogs|tigers|bears|cougars|eagles|hawks|cardinals|cavaliers|hokies|demon deacons|tar heels|blue devils|orange|panthers|yellow jackets|seminoles|hurricanes|fighting irish|red raiders|longhorns|aggies|sooners|cowboys|jayhawks|cyclones|horned frogs|mountaineers|golden eagles|musketeers|hoyas|friars|pirates|red storm|bluejays|boilermakers|hoosiers|hawkeyes|spartans|buckeyes|nittany lions|golden gophers|cornhuskers|terrapins|scarlet knights|bruins|trojans|ducks|huskies|beavers|sun devils|buffaloes|utes|razorbacks|rebels|crimson tide|volunteers|gators|gamecocks|commodores|bearcats|knights)$', '');
    teamName = strtrim(teamName);

    % Exclusion list
    excludePatterns = {'eastern michigan', 'western michigan', 'central michigan', ...
        'northern illinois', 'ball state', 'kent state', 'bowling green', ...
        'texas state', 'texas southern', 'utah state', 'utah valley', ...
        'arkansas state', 'florida international', 'florida atlantic', ...
        'tennessee state', 'tennessee tech', 'middle tennessee', ...
        'eastern kentucky', 'western kentucky', 'northern kentucky'};

    for i = 1:numel(excludePatterns)
        if contains(teamName, excludePatterns{i})
            return;
        end
    end

    % Name mappings
    nameMap = {
        'michigan state', 'michigan st.';
        'ohio state', 'ohio st.';
        'penn state', 'penn st.';
        'iowa state', 'iowa st.';
        'kansas state', 'kansas st.';
        'mississippi state', 'mississippi st.';
        'oklahoma state', 'oklahoma st.';
        'arizona state', 'arizona st.';
        'uconn', 'uconn';
        'connecticut', 'uconn';
    };

    for i = 1:size(nameMap, 1)
        if strcmp(teamName, nameMap{i, 1})
            teamName = nameMap{i, 2};
            break;
        end
    end

    % Search database
    for i = 1:length(teamData)
        dbName = lower(teamData(i).name);

        if strcmp(teamName, dbName)
            idx = i;
            return;
        end

        if startsWith(teamName, dbName) || startsWith(dbName, teamName)
            idx = i;
            return;
        end
    end
end

function shortName = getShortName(fullName)
    parts = strsplit(fullName, ' ');
    if length(parts) >= 2
        if any(strcmpi(parts{1}, {'North', 'South', 'East', 'West', 'New', 'San', 'St.', 'Notre'}))
            if length(parts) >= 3
                shortName = strjoin(parts(1:2), ' ');
            else
                shortName = parts{1};
            end
        else
            shortName = parts{1};
        end
    else
        shortName = fullName;
    end
end

function result = ternary(condition, trueVal, falseVal)
    if condition
        result = trueVal;
    else
        result = falseVal;
    end
end

function saveBacktestResults(results)
    % Save backtest results for all-time tracking

    if isempty(results)
        return;
    end

    resultsFile = fullfile(fileparts(mfilename('fullpath')), 'backtestHistory.mat');

    if isfile(resultsFile)
        saved = load(resultsFile);
        history = saved.history;
    else
        history = struct([]);
    end

    % Add today's results (avoid duplicates)
    yesterday = datestr(now - 1, 'yyyy-mm-dd');
    existingDates = {};
    if ~isempty(history)
        existingDates = {history.date};
    end

    for i = 1:length(results)
        % Check if already saved
        isDuplicate = false;
        for j = 1:length(history)
            if strcmp(history(j).date, results(i).date) && ...
               strcmp(history(j).homeTeam, results(i).homeTeam)
                isDuplicate = true;
                break;
            end
        end

        if ~isDuplicate
            if isempty(history)
                history = results(i);
            else
                history(end+1) = results(i); %#ok<AGROW>
            end
        end
    end

    save(resultsFile, 'history');
end

function showAllTimeSummary()
    % Show all-time backtest performance

    resultsFile = fullfile(fileparts(mfilename('fullpath')), 'backtestHistory.mat');

    if ~isfile(resultsFile)
        fprintf('No backtest history found. Run betBacktest() first.\n');
        return;
    end

    saved = load(resultsFile);
    history = saved.history;

    if isempty(history)
        fprintf('No backtest results recorded.\n');
        return;
    end

    fprintf('\n============================================\n');
    fprintf('   ALL-TIME BACKTEST SUMMARY\n');
    fprintf('============================================\n\n');

    fprintf('Total games analyzed: %d\n', length(history));

    % Unique dates
    dates = unique({history.date});
    fprintf('Days tracked: %d\n\n', length(dates));

    % Model accuracy
    if isfield(history, 'spreadCorrect')
        correctPicks = sum([history.spreadCorrect]);
        fprintf('MODEL ACCURACY:\n');
        fprintf('  Correct side picks: %d/%d (%.1f%%)\n\n', ...
            correctPicks, length(history), 100*correctPicks/length(history));
    end

    % Betting results
    if isfield(history, 'bettingSpread')
        bettedGames = history(~isnan([history.bettingSpread]));
        if ~isempty(bettedGames)
            fprintf('BETTING RESULTS:\n');
            spreadWins = sum([bettedGames.spreadWin]);
            spreadTotal = length(bettedGames);
            pct = 100*spreadWins/spreadTotal;
            roi = 100 * (spreadWins * (100/110) - (spreadTotal - spreadWins)) / spreadTotal;

            fprintf('  Spreads: %d-%d (%.1f%%)\n', spreadWins, spreadTotal - spreadWins, pct);
            fprintf('  ROI: %+.1f%%\n', roi);
            fprintf('  Break-even: 52.4%%\n\n');

            % By confidence
            fprintf('BY CONFIDENCE:\n');
            for conf = {'High', 'Medium', 'Low'}
                confGames = bettedGames(strcmp({bettedGames.confidence}, conf{1}));
                if ~isempty(confGames)
                    wins = sum([confGames.spreadWin]);
                    total = length(confGames);
                    fprintf('  %s: %d-%d (%.1f%%)\n', conf{1}, wins, total - wins, 100*wins/total);
                end
            end
        end
    end

    % Recent results
    fprintf('\nRECENT RESULTS (Last 5 days):\n');
    recentDates = dates(max(1, end-4):end);
    for d = 1:length(recentDates)
        dateGames = history(strcmp({history.date}, recentDates{d}));
        if ~isempty(dateGames) && isfield(dateGames, 'bettingSpread')
            bettedDay = dateGames(~isnan([dateGames.bettingSpread]));
            if ~isempty(bettedDay)
                wins = sum([bettedDay.spreadWin]);
                total = length(bettedDay);
                fprintf('  %s: %d-%d\n', recentDates{d}, wins, total - wins);
            else
                fprintf('  %s: %d games (no lines)\n', recentDates{d}, length(dateGames));
            end
        end
    end
end
