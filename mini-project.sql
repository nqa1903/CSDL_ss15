drop database if exists data;
create database data;
use data;

create table Users (
    user_id int primary key auto_increment,
    username varchar(50) not null unique,
    password varchar(255) not null,
    email varchar(100) not null unique,
    created_at datetime default current_timestamp
);

create table Posts (
    post_id int primary key auto_increment,
    user_id int,
    content text not null,
    like_count int default 0,
    created_at datetime default current_timestamp,
    foreign key (user_id) references Users(user_id) on delete cascade
);

create table Comments (
    comment_id int primary key auto_increment,
    post_id int,
    user_id int,
    content text not null,
    created_at datetime default current_timestamp,
    foreign key (post_id) references Posts(post_id) on delete cascade,
    foreign key (user_id) references Users(user_id) on delete cascade
);

create table Likes (
    user_id int,
    post_id int,
    created_at datetime default current_timestamp,
    primary key (user_id, post_id),
    foreign key (user_id) references Users(user_id) on delete cascade,
    foreign key (post_id) references Posts(post_id) on delete cascade
);

create table Friends (
    user_id int,
    friend_id int,
    status varchar(20) default 'pending' check (status in ('pending','accepted')),
    created_at datetime default current_timestamp,
    primary key (user_id, friend_id),
    foreign key (user_id) references Users(user_id) on delete cascade,
    foreign key (friend_id) references Users(user_id) on delete cascade
);

create table user_log (
    log_id int primary key auto_increment,
    user_id int,
    action varchar(50),
    log_time datetime default current_timestamp
);

create table post_log (
    log_id int primary key auto_increment,
    post_id int,
    action varchar(50),
    log_time datetime default current_timestamp
);

create table like_log (
    log_id int primary key auto_increment,
    user_id int,
    post_id int,
    action varchar(20),
    log_time datetime default current_timestamp
);

create table friend_log (
    log_id int primary key auto_increment,
    user_id int,
    friend_id int,
    action varchar(50),
    log_time datetime default current_timestamp
);

delimiter //

create trigger tg_user_register
after insert on Users
for each row
begin
    insert into user_log(user_id, action) values (new.user_id, 'register');
end;
//

create trigger tg_post_create
after insert on Posts
for each row
begin
    insert into post_log(post_id, action) values (new.post_id, 'create_post');
end;
//

create trigger tg_like_add
after insert on Likes
for each row
begin
    update Posts set like_count = like_count + 1 where post_id = new.post_id;
    insert into like_log(user_id, post_id, action) values (new.user_id, new.post_id, 'like');
end;
//

create trigger tg_like_remove
after delete on Likes
for each row
begin
    update Posts set like_count = like_count - 1 where post_id = old.post_id;
    insert into like_log(user_id, post_id, action) values (old.user_id, old.post_id, 'unlike');
end;
//

create trigger tg_friend_request
after insert on Friends
for each row
begin
    insert into friend_log(user_id, friend_id, action)
    values (new.user_id, new.friend_id, 'send_request');
end;
//

create trigger tg_friend_accept
after update on Friends
for each row
begin
    if old.status = 'pending' and new.status = 'accepted' then
        insert ignore into Friends(user_id, friend_id, status)
        values (new.friend_id, new.user_id, 'accepted');
        insert into friend_log(user_id, friend_id, action)
        values (new.user_id, new.friend_id, 'accept_request');
    end if;
end;
//

create procedure sp_register_user(
    in p_username varchar(50),
    in p_password varchar(255),
    in p_email varchar(100)
)
begin
    if exists (select 1 from Users where username = p_username) then
        signal sqlstate '45000' set message_text = 'Username exists';
    end if;

    if exists (select 1 from Users where email = p_email) then
        signal sqlstate '45000' set message_text = 'Email exists';
    end if;

    insert into Users(username, password, email)
    values (p_username, p_password, p_email);
end;
//

create procedure sp_create_post(
    in p_user_id int,
    in p_content text
)
begin
    if p_content is null or length(trim(p_content)) = 0 then
        signal sqlstate '45000' set message_text = 'Content empty';
    end if;

    insert into Posts(user_id, content) values (p_user_id, p_content);
end;
//

create procedure sp_send_friend_request(
    in p_sender_id int,
    in p_receiver_id int
)
begin
    if p_sender_id = p_receiver_id then
        signal sqlstate '45000' set message_text = 'Cannot add yourself';
    end if;

    if exists (
        select 1 from Friends
        where user_id = p_sender_id and friend_id = p_receiver_id
    ) then
        signal sqlstate '45000' set message_text = 'Request exists';
    end if;

    insert into Friends(user_id, friend_id) values (p_sender_id, p_receiver_id);
end;
//

create procedure sp_manage_friend(
    in p_user_id int,
    in p_friend_id int,
    in p_action varchar(20)
)
begin
    start transaction;

    if p_action = 'delete' then
        delete from Friends
        where (user_id = p_user_id and friend_id = p_friend_id)
           or (user_id = p_friend_id and friend_id = p_user_id);
    end if;

    if row_count() = 0 then
        rollback;
    else
        commit;
    end if;
end;
//

create procedure sp_delete_post(
    in p_post_id int,
    in p_user_id int
)
begin
    start transaction;

    if not exists (
        select 1 from Posts where post_id = p_post_id and user_id = p_user_id
    ) then
        rollback;
        signal sqlstate '45000' set message_text = 'No permission';
    end if;

    delete from Posts where post_id = p_post_id;

    commit;
end;
//

create procedure sp_delete_user(
    in p_user_id int
)
begin
    start transaction;

    delete from Users where user_id = p_user_id;

    if row_count() = 0 then
        rollback;
    else
        commit;
    end if;
end;
//

delimiter ;
