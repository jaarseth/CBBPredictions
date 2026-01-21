function betLogger(action, varargin)
% BETLOGGER - Logs all betting predictions for tracking accuracy
%
% Usage:
%   betLogger('log')              - Log today's predictions from cbbAnalyzer
%   betLogger('view')             - View recent logged predictions
%   betLogger('view', 7)          - View last 7 days of predictions
%   betLogger('export')           - Export all logs to CSV
%   betLogger('stats')            - Show overall prediction statistics
%   betLogger('clear')            - Clear all logged predictions
%
% Predictions are saved to: betPredictionLog.mat

    logFile = fullfile(fileparts(mfilename('fullpath')), 'betPredictionLog.mat');

    switch lower(action)
        case 'log'
            logPredictions(logFile);
        case 'view'
            if nargin >= 2
                viewPredictions(logFile, varargin{1});
            else
                viewPredictions(logFile, 3);  % Default: last 3 days
            end
        case 'export'
            exportToCSV(logFile);
        case 'stats'
            showStats(logFile);
        case 'clear'
            clearLog(logFile);
        otherwise
            fprintf('Unknown action: %s\n', action);
            fprintf('Valid actions: log, view, export, stats, clear\n');
    end
end

function logPredictions(logFile)
    % Run cbbAnalyzer and log all predictions

    fprintf('========================================\n');
    fprintf('   LOGGING PREDICTIONS\n');
    fprintf('   %s\n', datestr(now, 'yyyy-mm-dd HH:MM'));
    fprintf('========================================\n\n');

    % Load existing log or create new
    if isfile(logFile)
        data = load(logFile);
        predictions = data.predictions;
    else
        predictions = struct('date', {}, 'time', {}, 'awayTeam', {}, 'homeTeam', {}, ...
                            'predictedAway', {}, 'predictedHome', {}, ...
                            'predictedSpread', {}, 'predictedTotal', {}, ...
                            'bettingSpread', {}, 'bettingTotal', {}, ...
                            'spreadEdge', {}, 'totalEdge', {}, ...
                            'recommendation', {}, 'confidence', {}, ...
                            'actualAway', {}, 'actualHome', {}, ...
                            'spreadResult', {}, 'totalResult', {}, ...
                            'checked', {});
    end

    % Get today's predictions by running analysis
    fprintf('Fetching today''s games and predictions...\n\n');

    % Load team data
    cacheFile = fullfile(fileparts(mfilename('fullpath')), 'cbb_efficiency_cache.mat');
    if isfile(cacheFile)
        cached = load(cacheFile);
        teamData = cached.teamData;
    else
        fprintf('No cached data found. Run cbbAnalyzer() first.\n');
        return;
    end

    % Fetch odds
    apiKey = '08edf5ff90d668ba1ab24f3a13a17e0b';
    url = sprintf('https://api.the-odds-api.com/v4/sports/basketball_ncaab/odds/?apiKey=%s&regions=us&markets=h2h,spreads,totals&oddsFormat=american', apiKey);

    options = weboptions('Timeout', 30, 'ContentType', 'json');
    try
        games = webread(url, options);
    catch ME
        fprintf('Error fetching odds: %s\n', ME.message);
        return;
    end

    if isempty(games)
        fprintf('No games found.\n');
        return;
    end

    todayStr = datestr(now, 'yyyy-mm-dd');
    logged = 0;
    skipped = 0;

    for i = 1:length(games)
        game = games(i);

        % Check if game is today/tomorrow
        try
            gameDateTime = datetime(game.commence_time, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss''Z''', 'TimeZone', 'UTC');
            gameDateTime.TimeZone = 'America/New_York';
            gameDate = datestr(gameDateTime, 'yyyy-mm-dd');
            gameTime = datestr(gameDateTime, 'HH:MM');

            if gameDateTime > datetime('now', 'TimeZone', 'America/New_York') + days(1)
                continue;
            end
        catch
            continue;
        end

        % Check if already logged
        alreadyLogged = false;
        for j = 1:length(predictions)
            if strcmp(predictions(j).date, gameDate) && ...
               strcmp(predictions(j).awayTeam, game.away_team) && ...
               strcmp(predictions(j).homeTeam, game.home_team)
                alreadyLogged = true;
                break;
            end
        end

        if alreadyLogged
            skipped = skipped + 1;
            continue;
        end

        % Find teams in database
        homeIdx = findTeamSimple(game.home_team, teamData);
        awayIdx = findTeamSimple(game.away_team, teamData);

        if isempty(homeIdx) || isempty(awayIdx)
            continue;  % Skip non-Power 5 games
        end

        % Get betting lines
        [spread, total, ~, ~] = extractOddsSimple(game.bookmakers, game.home_team);

        if isempty(spread)
            continue;
        end

        % Calculate prediction (simplified version of analyzeGame)
        homeTeam = teamData(homeIdx);
        awayTeam = teamData(awayIdx);

        [predAway, predHome, predSpread, predTotal] = calculatePrediction(homeTeam, awayTeam);

        spreadEdge = predSpread - spread;
        totalEdge = predTotal - total;

        % Determine recommendation
        recommendation = '';
        confidence = 'Low';

        if abs(spreadEdge) >= 2
            if spreadEdge > 0
                recommendation = sprintf('%s %+.1f', game.away_team, -spread);
            else
                recommendation = sprintf('%s %+.1f', game.home_team, spread);
            end

            if abs(spreadEdge) >= 4
                confidence = 'High';
            elseif abs(spreadEdge) >= 3
                confidence = 'Medium';
            end
        end

        if abs(totalEdge) >= 3
            if totalEdge > 0
                recommendation = [recommendation sprintf(' | OVER %.1f', total)];
            else
                recommendation = [recommendation sprintf(' | UNDER %.1f', total)];
            end
        end

        if isempty(recommendation)
            recommendation = 'No bet';
        end

        % Log the prediction
        idx = length(predictions) + 1;
        predictions(idx).date = gameDate;
        predictions(idx).time = gameTime;
        predictions(idx).awayTeam = game.away_team;
        predictions(idx).homeTeam = game.home_team;
        predictions(idx).predictedAway = predAway;
        predictions(idx).predictedHome = predHome;
        predictions(idx).predictedSpread = predSpread;
        predictions(idx).predictedTotal = predTotal;
        predictions(idx).bettingSpread = spread;
        predictions(idx).bettingTotal = total;
        predictions(idx).spreadEdge = spreadEdge;
        predictions(idx).totalEdge = totalEdge;
        predictions(idx).recommendation = recommendation;
        predictions(idx).confidence = confidence;
        predictions(idx).actualAway = NaN;
        predictions(idx).actualHome = NaN;
        predictions(idx).spreadResult = '';
        predictions(idx).totalResult = '';
        predictions(idx).checked = false;

        logged = logged + 1;

        fprintf('Logged: %s @ %s (%s)\n', game.away_team, game.home_team, gameTime);
        fprintf('  Prediction: %.1f - %.1f | Spread: %+.1f | Edge: %+.1f\n', ...
            predAway, predHome, predSpread, spreadEdge);
        fprintf('  Bet: %s (%s)\n\n', recommendation, confidence);
    end

    % Save log
    save(logFile, 'predictions');

    fprintf('========================================\n');
    fprintf('Logged %d new predictions (%d skipped - already logged)\n', logged, skipped);
    fprintf('Total predictions in database: %d\n', length(predictions));
    fprintf('========================================\n');
end

function viewPredictions(logFile, days)
    % View recent predictions

    if ~isfile(logFile)
        fprintf('No prediction log found. Run betLogger(''log'') first.\n');
        return;
    end

    data = load(logFile);
    predictions = data.predictions;

    if isempty(predictions)
        fprintf('No predictions logged yet.\n');
        return;
    end

    fprintf('========================================\n');
    fprintf('   RECENT PREDICTIONS (Last %d days)\n', days);
    fprintf('========================================\n\n');

    cutoffDate = datestr(now - days, 'yyyy-mm-dd');

    for i = 1:length(predictions)
        p = predictions(i);

        if strcmp(p.date, cutoffDate) < 0
            continue;
        end

        fprintf('%s %s: %s @ %s\n', p.date, p.time, p.awayTeam, p.homeTeam);
        fprintf('  Predicted: %.1f - %.1f (Spread: %+.1f, Total: %.1f)\n', ...
            p.predictedAway, p.predictedHome, p.predictedSpread, p.predictedTotal);
        fprintf('  Line: Spread %+.1f, Total %.1f\n', p.bettingSpread, p.bettingTotal);
        fprintf('  Edge: Spread %+.1f, Total %+.1f\n', p.spreadEdge, p.totalEdge);
        fprintf('  Bet: %s (%s)\n', p.recommendation, p.confidence);

        if p.checked
            fprintf('  RESULT: %s %d - %s %d\n', p.awayTeam, p.actualAway, p.homeTeam, p.actualHome);
            fprintf('  Spread: %s | Total: %s\n', p.spreadResult, p.totalResult);
        else
            fprintf('  Result: Pending\n');
        end
        fprintf('\n');
    end
end

function exportToCSV(logFile)
    % Export all predictions to CSV

    if ~isfile(logFile)
        fprintf('No prediction log found.\n');
        return;
    end

    data = load(logFile);
    predictions = data.predictions;

    csvFile = fullfile(fileparts(logFile), sprintf('betLog_%s.csv', datestr(now, 'yyyymmdd')));

    fid = fopen(csvFile, 'w');
    fprintf(fid, 'Date,Time,AwayTeam,HomeTeam,PredAway,PredHome,PredSpread,PredTotal,');
    fprintf(fid, 'BetSpread,BetTotal,SpreadEdge,TotalEdge,Recommendation,Confidence,');
    fprintf(fid, 'ActualAway,ActualHome,SpreadResult,TotalResult,Checked\n');

    for i = 1:length(predictions)
        p = predictions(i);
        fprintf(fid, '%s,%s,"%s","%s",%.1f,%.1f,%.1f,%.1f,', ...
            p.date, p.time, p.awayTeam, p.homeTeam, ...
            p.predictedAway, p.predictedHome, p.predictedSpread, p.predictedTotal);
        fprintf(fid, '%.1f,%.1f,%.1f,%.1f,"%s",%s,', ...
            p.bettingSpread, p.bettingTotal, p.spreadEdge, p.totalEdge, ...
            p.recommendation, p.confidence);

        if p.checked
            fprintf(fid, '%d,%d,%s,%s,true\n', p.actualAway, p.actualHome, p.spreadResult, p.totalResult);
        else
            fprintf(fid, ',,,,false\n');
        end
    end

    fclose(fid);
    fprintf('Exported %d predictions to: %s\n', length(predictions), csvFile);
end

function showStats(logFile)
    % Show overall prediction statistics

    if ~isfile(logFile)
        fprintf('No prediction log found.\n');
        return;
    end

    data = load(logFile);
    predictions = data.predictions;

    fprintf('========================================\n');
    fprintf('   PREDICTION STATISTICS\n');
    fprintf('========================================\n\n');

    total = length(predictions);
    checked = sum([predictions.checked]);

    fprintf('Total Predictions: %d\n', total);
    fprintf('Results Checked: %d\n', checked);
    fprintf('Pending: %d\n\n', total - checked);

    if checked == 0
        fprintf('No results to analyze yet. Run betResults() after games complete.\n');
        return;
    end

    % Calculate ATS record
    spreadWins = 0;
    spreadLosses = 0;
    spreadPush = 0;
    totalWins = 0;
    totalLosses = 0;
    totalPush = 0;

    % By confidence
    highWins = 0; highTotal = 0;
    medWins = 0; medTotal = 0;
    lowWins = 0; lowTotal = 0;

    for i = 1:length(predictions)
        p = predictions(i);
        if ~p.checked
            continue;
        end

        % Spread results
        if strcmp(p.spreadResult, 'WIN')
            spreadWins = spreadWins + 1;
            switch p.confidence
                case 'High'
                    highWins = highWins + 1; highTotal = highTotal + 1;
                case 'Medium'
                    medWins = medWins + 1; medTotal = medTotal + 1;
                case 'Low'
                    lowWins = lowWins + 1; lowTotal = lowTotal + 1;
            end
        elseif strcmp(p.spreadResult, 'LOSS')
            spreadLosses = spreadLosses + 1;
            switch p.confidence
                case 'High'
                    highTotal = highTotal + 1;
                case 'Medium'
                    medTotal = medTotal + 1;
                case 'Low'
                    lowTotal = lowTotal + 1;
            end
        else
            spreadPush = spreadPush + 1;
        end

        % Total results
        if strcmp(p.totalResult, 'WIN')
            totalWins = totalWins + 1;
        elseif strcmp(p.totalResult, 'LOSS')
            totalLosses = totalLosses + 1;
        else
            totalPush = totalPush + 1;
        end
    end

    fprintf('=== SPREAD BETTING ===\n');
    fprintf('Record: %d-%d-%d\n', spreadWins, spreadLosses, spreadPush);
    if (spreadWins + spreadLosses) > 0
        winPct = spreadWins / (spreadWins + spreadLosses) * 100;
        fprintf('Win %%: %.1f%%\n', winPct);

        % Calculate profit (assuming -110 odds)
        profit = spreadWins * 100 - spreadLosses * 110;
        fprintf('Profit/Loss: $%.2f (per $110 bet)\n', profit);

        % ROI
        totalWagered = (spreadWins + spreadLosses) * 110;
        roi = profit / totalWagered * 100;
        fprintf('ROI: %.1f%%\n', roi);
    end

    fprintf('\n=== BY CONFIDENCE ===\n');
    if highTotal > 0
        fprintf('High:   %d-%d (%.1f%%)\n', highWins, highTotal - highWins, highWins/highTotal*100);
    end
    if medTotal > 0
        fprintf('Medium: %d-%d (%.1f%%)\n', medWins, medTotal - medWins, medWins/medTotal*100);
    end
    if lowTotal > 0
        fprintf('Low:    %d-%d (%.1f%%)\n', lowWins, lowTotal - lowWins, lowWins/lowTotal*100);
    end

    fprintf('\n=== TOTALS BETTING ===\n');
    fprintf('Record: %d-%d-%d\n', totalWins, totalLosses, totalPush);
    if (totalWins + totalLosses) > 0
        fprintf('Win %%: %.1f%%\n', totalWins / (totalWins + totalLosses) * 100);
    end
end

function clearLog(logFile)
    if isfile(logFile)
        delete(logFile);
        fprintf('Prediction log cleared.\n');
    else
        fprintf('No log file to clear.\n');
    end
end

function [predAway, predHome, predSpread, predTotal] = calculatePrediction(homeTeam, awayTeam)
    % Simplified prediction calculation

    nationalAvg = 100.0;
    expectedTempo = (homeTeam.adjT + awayTeam.adjT) / 2;

    predHome = (homeTeam.adjO * awayTeam.adjD / nationalAvg) * expectedTempo / 100;
    predAway = (awayTeam.adjO * homeTeam.adjD / nationalAvg) * expectedTempo / 100;

    % Home court advantage
    if isfield(homeTeam, 'homeAdj')
        predHome = predHome + homeTeam.homeAdj / 2;
        predAway = predAway + awayTeam.awayAdj / 2;
    else
        predHome = predHome + 1.75;
        predAway = predAway - 1.75;
    end

    % SOS adjustment
    if isfield(homeTeam, 'sos') && homeTeam.sos > 0
        sosDiff = homeTeam.sos - awayTeam.sos;
        predHome = predHome + sosDiff * 2;
        predAway = predAway - sosDiff * 2;
    end

    predSpread = predAway - predHome;
    predTotal = predHome + predAway;
end

function idx = findTeamSimple(teamName, teamData)
    % Simplified team finder
    idx = [];
    teamName = lower(strtrim(teamName));

    % Exclusions
    excludes = {'eastern michigan', 'western michigan', 'texas state', 'utah state', ...
                'utah valley', 'tennessee state', 'arkansas state', 'florida int'};
    for i = 1:length(excludes)
        if contains(teamName, excludes{i})
            return;
        end
    end

    % Remove mascot names
    teamName = regexprep(teamName, '\s+(wildcats|badgers|wolverines|bulldogs|tigers|bears|cougars|eagles|cardinals|cavaliers|blue devils|panthers|boilermakers|hoosiers|hawkeyes|spartans|buckeyes|bruins|trojans|razorbacks|rebels|jayhawks|cyclones|cowboys|sooners|longhorns|aggies|utes|buffaloes|sun devils)$', '', 'ignorecase');
    teamName = strtrim(teamName);

    for i = 1:length(teamData)
        dbName = lower(teamData(i).name);
        if strcmp(teamName, dbName) || startsWith(teamName, dbName) || startsWith(dbName, teamName)
            idx = i;
            return;
        end
    end
end

function [spread, total, homeML, awayML] = extractOddsSimple(bookmakers, homeTeam)
    spread = []; total = []; homeML = []; awayML = [];

    if isempty(bookmakers), return; end

    for i = 1:length(bookmakers)
        book = bookmakers(i);
        for j = 1:length(book.markets)
            market = book.markets(j);
            switch market.key
                case 'spreads'
                    if isempty(spread)
                        for k = 1:length(market.outcomes)
                            if strcmp(market.outcomes(k).name, homeTeam)
                                spread = market.outcomes(k).point;
                            end
                        end
                    end
                case 'totals'
                    if isempty(total)
                        total = market.outcomes(1).point;
                    end
            end
        end
    end
end
