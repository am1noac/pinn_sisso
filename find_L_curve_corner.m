function corner_idx = find_L_curve_corner(L_physics, L_data)
% FIND_L_CURVE_CORNER - 寻找L曲线的拐点
%
% 输入:
%   L_physics - 物理损失向量
%   L_data    - 数据损失向量
%
% 输出:
%   corner_idx - 拐点索引
%
% 方法: 使用曲率最大值法

    % 确保输入是列向量
    L_physics = L_physics(:);
    L_data = L_data(:);
    n = length(L_physics);

    if n < 3
        warning('数据点太少，无法计算曲率。返回中间点。');
        corner_idx = ceil(n/2);
        return;
    end

    % 方法1: 曲率法
    % L曲线在对数空间中的参数表示: (log(L_physics), log(L_data))
    x = log10(L_physics);
    y = log10(L_data);

    % 过滤无效点
    valid = isfinite(x) & isfinite(y);
    if sum(valid) < 3
        warning('有效点太少。返回中间点。');
        corner_idx = ceil(n/2);
        return;
    end

    x = x(valid);
    y = y(valid);
    valid_indices = find(valid);

    % 计算一阶和二阶导数（使用中心差分）
    if length(x) == 3
        % 对于3个点，使用简单的二阶导数
        dx = diff(x);
        dy = diff(y);

        % 计算二阶导数
        d2y = diff(dy ./ dx);

        % 曲率近似
        curvature = abs(d2y);

        % 拐点在中间
        corner_idx_in_valid = 2;
    else
        % 对于更多点，使用更精确的方法
        dx = gradient(x);
        dy = gradient(y);

        ddx = gradient(dx);
        ddy = gradient(dy);

        % 曲率公式: κ = |x'y'' - y'x''| / (x'^2 + y'^2)^(3/2)
        numerator = abs(dx .* ddy - dy .* ddx);
        denominator = (dx.^2 + dy.^2).^(3/2);

        % 避免除零
        denominator(denominator < 1e-10) = 1e-10;

        curvature = numerator ./ denominator;

        % 过滤边界点（不可靠）
        curvature([1, end]) = 0;

        % 找到曲率最大的点
        [~, corner_idx_in_valid] = max(curvature);
    end

    % 映射回原始索引
    corner_idx = valid_indices(corner_idx_in_valid);

    % 方法2: 距离法（作为备选验证）
    % 将L曲线归一化到[0,1]区间
    x_norm = (x - min(x)) / (max(x) - min(x) + 1e-10);
    y_norm = (y - min(y)) / (max(y) - min(y) + 1e-10);

    % 计算每个点到直线（从起点到终点）的距离
    % 直线方程: 从(x_norm(1), y_norm(1))到(x_norm(end), y_norm(end))
    x1 = x_norm(1);
    y1 = y_norm(1);
    x2 = x_norm(end);
    y2 = y_norm(end);

    % 点到直线距离公式
    distances = abs((y2-y1)*x_norm - (x2-x1)*y_norm + x2*y1 - y2*x1) / ...
                sqrt((y2-y1)^2 + (x2-x1)^2 + 1e-10);

    [~, corner_idx_dist] = max(distances);
    corner_idx_dist = valid_indices(corner_idx_dist);

    % 如果两种方法差异较大，使用距离法（更稳健）
    if abs(corner_idx - corner_idx_dist) > 2 && n > 5
        fprintf('  注意: 曲率法和距离法结果不一致，使用距离法\n');
        corner_idx = corner_idx_dist;
    end

    % 确保拐点不在边界
    if corner_idx == 1
        corner_idx = min(2, n);
    elseif corner_idx == n
        corner_idx = max(1, n-1);
    end

end
