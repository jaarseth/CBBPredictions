function viewCBBRankings(varargin)
% VIEWCBBRANKINGS - Display current efficiency rankings for Power 5 teams
%
% Usage:
%   viewCBBRankings()           - Show top 25 overall
%   viewCBBRankings('SEC')      - Show teams from SEC only
%   viewCBBRankings('offense')  - Sort by offensive efficiency
%   viewCBBRankings('defense')  - Sort by defensive efficiency
%   viewCBBRankings('team', 'Duke')  - Look up specific team
%
% Examples:
%   viewCBBRankings()
%   viewCBBRankings('B10')
%   viewCBBRankings('defense')
%   viewCBBRankings('team', 'Auburn')

    % Load cached data
    cacheFile = fullfile(fileparts(mfilename('fullpath')), 'cbb_efficiency_cache.mat');

    if isfile(cacheFile)
        cached = load(cacheFile);
        teamData = cached.teamData;
        cacheAge = (now - cached.timestamp) * 24;
        fprintf('Data age: %.1f hours\n\n', cacheAge);
    else
        fprintf('No cached data found. Loading built-in data...\n\n');
        % Use built-in from cbbAnalyzer
        run('cbbAnalyzer');  % This will error but we need the function
        return;
    end

    % Parse arguments
    confFilter = '';
    sortBy = 'rank';
    teamLookup = '';
    showAll = false;

    i = 1;
    while i <= length(varargin)
        arg = varargin{i};
        if strcmpi(arg, 'team') && i < length(varargin)
            teamLookup = varargin{i+1};
            i = i + 2;
        elseif strcmpi(arg, 'offense')
            sortBy = 'offense';
            i = i + 1;
        elseif strcmpi(arg, 'defense')
            sortBy = 'defense';
            i = i + 1;
        elseif strcmpi(arg, 'all')
            showAll = true;
            i = i + 1;
        elseif any(strcmpi(arg, {'SEC', 'B10', 'B12', 'ACC', 'BE'}))
            confFilter = upper(arg);
            i = i + 1;
        else
            i = i + 1;
        end
    end

    % Team lookup mode
    if ~isempty(teamLookup)
        lookupTeam(teamLookup, teamData);
        return;
    end

    % Filter by conference
    if ~isempty(confFilter)
        mask = arrayfun(@(t) strcmpi(t.conference, confFilter), teamData);
        teamData = teamData(mask);
        fprintf('--- %s Conference Rankings ---\n\n', confFilter);
    else
        fprintf('--- Power 5 Rankings ---\n\n');
    end

    % Sort data
    switch sortBy
        case 'offense'
            [~, idx] = sort([teamData.adjO], 'descend');
            teamData = teamData(idx);
            fprintf('Sorted by Offensive Efficiency (AdjO)\n\n');
        case 'defense'
            [~, idx] = sort([teamData.adjD], 'ascend');
            teamData = teamData(idx);
            fprintf('Sorted by Defensive Efficiency (AdjD) - lower is better\n\n');
        otherwise
            [~, idx] = sort([teamData.rank], 'ascend');
            teamData = teamData(idx);
    end

    % Display
    numShow = min(25, length(teamData));
    if showAll
        numShow = length(teamData);
    end

    fprintf('%-4s %-22s %-5s %-8s %6s %6s %6s %6s\n', ...
        '#', 'Team', 'Conf', 'Record', 'AdjO', 'AdjD', 'AdjT', 'NetRtg');
    fprintf('%s\n', repmat('-', 1, 75));

    for i = 1:numShow
        t = teamData(i);
        netRating = t.adjO - t.adjD;
        fprintf('%-4d %-22s %-5s %-8s %6.1f %6.1f %6.1f %+6.1f\n', ...
            i, t.name, t.conference, t.record, t.adjO, t.adjD, t.adjT, netRating);
    end

    if ~showAll && length(teamData) > 25
        fprintf('\nShowing top 25 of %d teams. Use viewCBBRankings(''all'') to see all.\n', length(teamData));
    end

    % Conference summary
    fprintf('\n--- Conference Summary ---\n');
    confs = {'SEC', 'B10', 'B12', 'ACC', 'BE'};
    confNames = {'SEC', 'Big Ten', 'Big 12', 'ACC', 'Big East'};

    for i = 1:length(confs)
        mask = arrayfun(@(t) strcmpi(t.conference, confs{i}), teamData);
        confTeams = teamData(mask);
        if ~isempty(confTeams)
            avgO = mean([confTeams.adjO]);
            avgD = mean([confTeams.adjD]);
            fprintf('%-10s: %2d teams, Avg AdjO: %.1f, Avg AdjD: %.1f, Net: %+.1f\n', ...
                confNames{i}, length(confTeams), avgO, avgD, avgO - avgD);
        end
    end
end

function lookupTeam(teamName, teamData)
    % Look up a specific team

    teamName = lower(strtrim(teamName));

    for i = 1:length(teamData)
        if contains(lower(teamData(i).name), teamName)
            t = teamData(i);

            fprintf('\n========================================\n');
            fprintf('  %s (%s)\n', t.name, t.conference);
            fprintf('========================================\n\n');

            fprintf('Record: %s\n', t.record);
            fprintf('Overall Rank: %d\n\n', t.rank);

            fprintf('Efficiency Metrics:\n');
            fprintf('  Adjusted Offense (AdjO):  %.1f\n', t.adjO);
            fprintf('  Adjusted Defense (AdjD):  %.1f\n', t.adjD);
            fprintf('  Adjusted Tempo (AdjT):    %.1f\n', t.adjT);
            fprintf('  Net Rating:               %+.1f\n\n', t.adjO - t.adjD);

            % Interpretation
            fprintf('Analysis:\n');
            if t.adjO > 115
                fprintf('  - Elite offense (top tier scoring efficiency)\n');
            elseif t.adjO > 110
                fprintf('  - Good offense (above average efficiency)\n');
            elseif t.adjO > 105
                fprintf('  - Average offense\n');
            else
                fprintf('  - Below average offense\n');
            end

            if t.adjD < 90
                fprintf('  - Elite defense (top tier defensive efficiency)\n');
            elseif t.adjD < 95
                fprintf('  - Good defense (above average efficiency)\n');
            elseif t.adjD < 100
                fprintf('  - Average defense\n');
            else
                fprintf('  - Below average defense\n');
            end

            if t.adjT > 70
                fprintf('  - Fast-paced team (up-tempo style)\n');
            elseif t.adjT < 65
                fprintf('  - Slow-paced team (methodical style)\n');
            else
                fprintf('  - Average tempo\n');
            end

            return;
        end
    end

    fprintf('Team "%s" not found in database.\n', teamName);
end
