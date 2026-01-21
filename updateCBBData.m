function updateCBBData()
% UPDATECBBDATA - Update college basketball efficiency data from Bart Torvik
%
% Fetches fresh data and updates the CSV file with all metrics:
% AdjO, AdjD, AdjT, Record, Rank, Barthag, SOS, Luck, HCA
%
% Usage: updateCBBData()

    fprintf('\n============================================\n');
    fprintf('   UPDATING CBB EFFICIENCY DATA\n');
    fprintf('============================================\n\n');

    csvFile = fullfile(fileparts(mfilename('fullpath')), 'cbb_efficiency_data.csv');
    cacheFile = fullfile(fileparts(mfilename('fullpath')), 'cbb_efficiency_cache.mat');

    % Determine current season year
    currentMonth = month(datetime('now'));
    if currentMonth >= 10
        season = year(datetime('now')) + 1;
    else
        season = year(datetime('now'));
    end

    fprintf('Fetching %d season data from Bart Torvik...\n\n', season);

    % Power 5 conferences
    power5 = {'SEC', 'B10', 'B12', 'ACC', 'BE'};

    % Try JSON endpoint first (more reliable, less bot protection)
    try
        jsonUrl = sprintf('https://barttorvik.com/%d_team_results.json', season);
        options = weboptions('Timeout', 60, 'ContentType', 'json', ...
            'UserAgent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36', ...
            'HeaderFields', {'Accept', 'application/json'; 'Accept-Language', 'en-US,en;q=0.9'});

        fprintf('Trying JSON endpoint: %s\n', jsonUrl);
        data = webread(jsonUrl, options);

        if ~isempty(data)
            teamData = parseJsonData(data, power5);

            if ~isempty(teamData)
                % Save to CSV
                saveToCSV(teamData, csvFile);

                % Save to cache
                timestamp = now; %#ok<NASGU>
                save(cacheFile, 'teamData', 'timestamp');

                fprintf('\nSuccessfully updated %d Power 5 teams!\n', length(teamData));
                fprintf('CSV saved to: %s\n', csvFile);
                fprintf('Cache saved to: %s\n', cacheFile);

                % Display top 25
                displayTopTeams(teamData, 25);
                return;
            end
        end
    catch ME
        fprintf('JSON fetch failed: %s\n', ME.message);
    end

    % Fallback: Try HTML scraping
    try
        fprintf('\nTrying HTML scraping...\n');
        htmlUrl = sprintf('https://barttorvik.com/trank.php?year=%d&sort=&top=0&conlimit=All', season);
        options = weboptions('Timeout', 60, 'ContentType', 'text', ...
            'UserAgent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36');

        html = webread(htmlUrl, options);
        teamData = parseHtmlData(html, power5);

        if ~isempty(teamData)
            saveToCSV(teamData, csvFile);
            timestamp = now; %#ok<NASGU>
            save(cacheFile, 'teamData', 'timestamp');

            fprintf('\nSuccessfully updated %d Power 5 teams!\n', length(teamData));
            displayTopTeams(teamData, 25);
            return;
        end
    catch ME
        fprintf('HTML scraping failed: %s\n', ME.message);
    end

    % All methods failed
    fprintf('\n=======================================================\n');
    fprintf('  AUTOMATIC UPDATE FAILED\n');
    fprintf('=======================================================\n');
    fprintf('\nBart Torvik has bot protection that blocks MATLAB.\n\n');
    fprintf('MANUAL UPDATE OPTIONS:\n');
    fprintf('1. Go to barttorvik.com in your browser\n');
    fprintf('2. Copy the data table to Excel\n');
    fprintf('3. Save as CSV with columns:\n');
    fprintf('   Team,Conf,AdjO,AdjD,AdjT,Record,Rank,Barthag,SOS,Luck,HCA\n');
    fprintf('4. Save to: %s\n\n', csvFile);

    resp = input('Would you like to import from a CSV file now? (y/n): ', 's');
    if strcmpi(resp, 'y')
        [file, path] = uigetfile('*.csv', 'Select Bart Torvik CSV export');
        if file ~= 0
            importAndEnhanceCSV(fullfile(path, file), csvFile, cacheFile);
        end
    end
end

function teamData = parseJsonData(data, power5)
    % Parse team data from Bart Torvik JSON

    teamData = struct('name', {}, 'conference', {}, 'adjO', {}, 'adjD', {}, ...
                      'adjT', {}, 'record', {}, 'rank', {}, 'barthag', {}, ...
                      'sos', {}, 'luck', {}, 'hca', {});

    % Conference name mapping
    confMap = containers.Map(...
        {'Big Ten', 'Big 12', 'SEC', 'ACC', 'Big East', 'B10', 'B12', 'BE'}, ...
        {'B10', 'B12', 'SEC', 'ACC', 'BE', 'B10', 'B12', 'BE'});

    for i = 1:length(data)
        try
            team = data(i);

            % Get conference
            if isfield(team, 'conf')
                conf = team.conf;
            elseif isfield(team, 'Conf')
                conf = team.Conf;
            else
                continue;
            end

            % Map conference name
            if isKey(confMap, conf)
                conf = confMap(conf);
            end

            % Only Power 5
            if ~any(strcmp(conf, power5))
                continue;
            end

            idx = length(teamData) + 1;

            % Team name
            if isfield(team, 'team')
                teamData(idx).name = team.team;
            elseif isfield(team, 'Team')
                teamData(idx).name = team.Team;
            end

            teamData(idx).conference = conf;

            % Core efficiency stats
            if isfield(team, 'adjoe')
                teamData(idx).adjO = team.adjoe;
            elseif isfield(team, 'AdjOE')
                teamData(idx).adjO = team.AdjOE;
            else
                teamData(idx).adjO = 100;
            end

            if isfield(team, 'adjde')
                teamData(idx).adjD = team.adjde;
            elseif isfield(team, 'AdjDE')
                teamData(idx).adjD = team.AdjDE;
            else
                teamData(idx).adjD = 100;
            end

            % Tempo
            if isfield(team, 'adjt')
                teamData(idx).adjT = team.adjt;
            elseif isfield(team, 'AdjT')
                teamData(idx).adjT = team.AdjT;
            else
                teamData(idx).adjT = 68;
            end

            % Record
            if isfield(team, 'wins') && isfield(team, 'losses')
                teamData(idx).record = sprintf('%d-%d', team.wins, team.losses);
            elseif isfield(team, 'rec')
                teamData(idx).record = team.rec;
            else
                teamData(idx).record = 'N/A';
            end

            % Rank
            if isfield(team, 'barthag_rk')
                teamData(idx).rank = team.barthag_rk;
            elseif isfield(team, 'rk')
                teamData(idx).rank = team.rk;
            else
                teamData(idx).rank = idx;
            end

            % Barthag (win probability)
            if isfield(team, 'barthag')
                teamData(idx).barthag = team.barthag;
            else
                % Calculate from efficiency
                netRtg = teamData(idx).adjO - teamData(idx).adjD;
                teamData(idx).barthag = 0.5 + netRtg / 40;
            end

            % Strength of Schedule
            if isfield(team, 'sos')
                teamData(idx).sos = team.sos;
            elseif isfield(team, 'opp_adjEM')
                teamData(idx).sos = team.opp_adjEM;
            else
                teamData(idx).sos = 0;
            end

            % Luck
            if isfield(team, 'luck')
                teamData(idx).luck = team.luck;
            else
                teamData(idx).luck = 0;
            end

            % Home Court Advantage (home efficiency - away efficiency)
            if isfield(team, 'home_adjoe') && isfield(team, 'road_adjoe')
                teamData(idx).hca = team.home_adjoe - team.road_adjoe;
            elseif isfield(team, 'hca')
                teamData(idx).hca = team.hca;
            else
                teamData(idx).hca = 3.5;  % Default
            end

        catch
            continue;
        end
    end

    % Sort by rank
    if ~isempty(teamData)
        [~, sortIdx] = sort([teamData.rank]);
        teamData = teamData(sortIdx);
    end
end

function teamData = parseHtmlData(html, power5)
    % Parse team data from Bart Torvik HTML (fallback)

    teamData = struct('name', {}, 'conference', {}, 'adjO', {}, 'adjD', {}, ...
                      'adjT', {}, 'record', {}, 'rank', {}, 'barthag', {}, ...
                      'sos', {}, 'luck', {}, 'hca', {});

    % Check for bot protection
    if contains(html, 'Verifying your browser')
        fprintf('Bot protection detected.\n');
        return;
    end

    rowPattern = '<tr[^>]*>(.*?)</tr>';
    rows = regexp(html, rowPattern, 'tokens');

    for i = 1:length(rows)
        rowHtml = rows{i}{1};

        if contains(rowHtml, '<th')
            continue;  % Skip header rows
        end

        cellPattern = '<td[^>]*>(.*?)</td>';
        cells = regexp(rowHtml, cellPattern, 'tokens');

        if length(cells) < 10
            continue;
        end

        try
            % Parse cells (column positions may vary)
            teamName = strtrim(regexprep(cells{2}{1}, '<[^>]*>', ''));
            conf = strtrim(regexprep(cells{3}{1}, '<[^>]*>', ''));

            if ~any(strcmp(conf, power5))
                continue;
            end

            idx = length(teamData) + 1;

            teamData(idx).name = teamName;
            teamData(idx).conference = conf;
            teamData(idx).rank = str2double(regexprep(cells{1}{1}, '<[^>]*>', ''));
            teamData(idx).record = strtrim(regexprep(cells{4}{1}, '<[^>]*>', ''));
            teamData(idx).adjO = str2double(regexprep(cells{5}{1}, '<[^>]*>', ''));
            teamData(idx).adjD = str2double(regexprep(cells{7}{1}, '<[^>]*>', ''));
            teamData(idx).adjT = str2double(regexprep(cells{9}{1}, '<[^>]*>', ''));

            % These may not be available from basic HTML
            teamData(idx).barthag = 0.5 + (teamData(idx).adjO - teamData(idx).adjD) / 40;
            teamData(idx).sos = 0;
            teamData(idx).luck = 0;
            teamData(idx).hca = 3.5;

        catch
            continue;
        end
    end
end

function saveToCSV(teamData, csvFile)
    % Save team data to CSV file

    fid = fopen(csvFile, 'w');
    if fid == -1
        error('Could not open CSV file for writing: %s', csvFile);
    end

    % Write header
    fprintf(fid, 'Team,Conf,AdjO,AdjD,AdjT,Record,Rank,Barthag,SOS,Luck,HCA\n');

    % Write data rows
    for i = 1:length(teamData)
        t = teamData(i);
        fprintf(fid, '%s,%s,%.1f,%.1f,%.1f,%s,%d,%.3f,%.2f,%.2f,%.1f\n', ...
            t.name, t.conference, t.adjO, t.adjD, t.adjT, ...
            t.record, t.rank, t.barthag, t.sos, t.luck, t.hca);
    end

    fclose(fid);
end

function importAndEnhanceCSV(inputFile, outputFile, cacheFile)
    % Import CSV and add missing columns with defaults

    try
        data = readtable(inputFile, 'TextType', 'string');

        % Power 5 conferences
        power5 = {'SEC', 'B10', 'B12', 'ACC', 'BE'};

        teamData = struct('name', {}, 'conference', {}, 'adjO', {}, 'adjD', {}, ...
                          'adjT', {}, 'record', {}, 'rank', {}, 'barthag', {}, ...
                          'sos', {}, 'luck', {}, 'hca', {});

        for i = 1:height(data)
            % Get conference
            if ismember('Conf', data.Properties.VariableNames)
                conf = char(data.Conf(i));
            elseif ismember('Conference', data.Properties.VariableNames)
                conf = char(data.Conference(i));
            else
                continue;
            end

            if ~any(strcmp(conf, power5))
                continue;
            end

            idx = length(teamData) + 1;

            % Required fields
            if ismember('Team', data.Properties.VariableNames)
                teamData(idx).name = char(data.Team(i));
            end
            teamData(idx).conference = conf;

            if ismember('AdjO', data.Properties.VariableNames)
                teamData(idx).adjO = data.AdjO(i);
            else
                teamData(idx).adjO = 100;
            end

            if ismember('AdjD', data.Properties.VariableNames)
                teamData(idx).adjD = data.AdjD(i);
            else
                teamData(idx).adjD = 100;
            end

            if ismember('AdjT', data.Properties.VariableNames)
                teamData(idx).adjT = data.AdjT(i);
            else
                teamData(idx).adjT = 68;
            end

            if ismember('Record', data.Properties.VariableNames)
                teamData(idx).record = char(data.Record(i));
            else
                teamData(idx).record = 'N/A';
            end

            if ismember('Rank', data.Properties.VariableNames)
                teamData(idx).rank = data.Rank(i);
            else
                teamData(idx).rank = idx;
            end

            % Optional fields with defaults
            if ismember('Barthag', data.Properties.VariableNames)
                teamData(idx).barthag = data.Barthag(i);
            else
                teamData(idx).barthag = 0.5 + (teamData(idx).adjO - teamData(idx).adjD) / 40;
            end

            if ismember('SOS', data.Properties.VariableNames)
                teamData(idx).sos = data.SOS(i);
            else
                teamData(idx).sos = 0;
            end

            if ismember('Luck', data.Properties.VariableNames)
                teamData(idx).luck = data.Luck(i);
            else
                teamData(idx).luck = 0;
            end

            if ismember('HCA', data.Properties.VariableNames)
                teamData(idx).hca = data.HCA(i);
            else
                teamData(idx).hca = 3.5;
            end
        end

        if ~isempty(teamData)
            % Sort by rank
            [~, sortIdx] = sort([teamData.rank]);
            teamData = teamData(sortIdx);

            % Save
            saveToCSV(teamData, outputFile);
            timestamp = now; %#ok<NASGU>
            save(cacheFile, 'teamData', 'timestamp');

            fprintf('\nImported and enhanced %d Power 5 teams!\n', length(teamData));
            displayTopTeams(teamData, 25);
        else
            fprintf('No Power 5 teams found in CSV.\n');
        end

    catch ME
        fprintf('Error importing CSV: %s\n', ME.message);
    end
end

function displayTopTeams(teamData, n)
    % Display top N teams

    fprintf('\n--- Top %d Power 5 Teams ---\n', min(n, length(teamData)));
    fprintf('%-4s %-20s %-5s %-7s %6s %6s %6s %5s %5s\n', ...
        'Rank', 'Team', 'Conf', 'Record', 'AdjO', 'AdjD', 'NetRtg', 'SOS', 'HCA');
    fprintf('%s\n', repmat('-', 1, 75));

    for i = 1:min(n, length(teamData))
        t = teamData(i);
        netRtg = t.adjO - t.adjD;
        fprintf('%-4d %-20s %-5s %-7s %6.1f %6.1f %+6.1f %5.1f %5.1f\n', ...
            t.rank, t.name, t.conference, t.record, ...
            t.adjO, t.adjD, netRtg, t.sos, t.hca);
    end
end
